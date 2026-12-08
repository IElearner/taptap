// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using MerchantKnights.Core;
using UnityEngine;
namespace MerchantKnights.Runtime
{
    // Opt-in normal HUD/quality/player-loop evidence, with a separate uncaptured
    // performance interval. No authority commands or fixture population changes.
    public sealed class TownAcceptancePlayerCheck:MonoBehaviour
    {
        private TownSession session;private string output;
        private bool allowAutomaticCameras,renderingExplicitly,highDefinition;
        private int automaticSceneRenders,automaticOtherRenders,explicitSceneRenders,startingVSyncCount;
        private sealed class FrameTiming
        {
            public double IntervalMs;
            public long StartTick,Steps;
            public readonly Dictionary<string,double> Phases=new Dictionary<string,double>();
        }
        private void CountCameraRender(Camera camera)
        {
            if(camera==session.CameraRig.Camera)
            {
                if(renderingExplicitly)explicitSceneRenders++;
                else automaticSceneRenders++;
            }
            else if(!renderingExplicitly)automaticOtherRenders++;
        }
        private static long? ResidentBytes()
        {
            try{using(var process=System.Diagnostics.Process.GetCurrentProcess())return process.WorkingSet64;}
            catch(NotSupportedException){return null;}
        }
        private readonly List<object> captures=new List<object>();
        private void Awake()
        {
            var option=Environment.GetCommandLineArgs().FirstOrDefault(x=>x.StartsWith("--town-acceptance-check=",StringComparison.Ordinal));
            if(option==null){enabled=false;return;}
            output=Path.GetFullPath(option.Substring("--town-acceptance-check=".Length));Directory.CreateDirectory(output);
            highDefinition=Environment.GetCommandLineArgs().Contains("--town-acceptance-hd");
            var size=highDefinition?new Vector2Int(1920,1080):new Vector2Int(1280,720);
            session=GetComponent<TownSession>();session.CameraRig.DisplaySizeOverride=size;session.CameraRig.Camera.aspect=(float)size.x/size.y;session.AutoStart=false;session.BundledReview=true;session.EnableOriginalInterface=true;session.enabled=false;
            allowAutomaticCameras=Environment.GetCommandLineArgs().Contains("--town-acceptance-allow-auto-camera");
            startingVSyncCount=QualitySettings.vSyncCount;
            // Only the opt-in offscreen measurement can change presentation pacing.
            if(Environment.GetCommandLineArgs().Contains("--town-acceptance-no-vsync"))QualitySettings.vSyncCount=0;
            if(!allowAutomaticCameras)
            {
                // The offscreen harness explicitly renders to its own target.
                // Keep Unity's automatic render loop out of the measurement.
                session.CameraRig.Camera.enabled=false;
            }
            var input=GetComponent<TownInput>();if(input)input.enabled=false;Application.runInBackground=true;
        }
        private IEnumerator Start()
        {
            var stack=new Stack<IEnumerator>();stack.Push(Run());
            while(stack.Count>0)
            {
                bool moved=false;object current=null;Exception error=null;
                try{moved=stack.Peek().MoveNext();if(moved)current=stack.Peek().Current;}catch(Exception e){error=e;}
                if(error!=null){File.WriteAllText(Path.Combine(output,"result.json"),Newtonsoft.Json.JsonConvert.SerializeObject(new{passed=false,error=error.ToString()}));Debug.LogException(error);Application.Quit(1);yield break;}
                if(!moved){stack.Pop();continue;}if(current is IEnumerator nested){stack.Push(nested);continue;}yield return current;
            }
            Application.Quit(0);
        }
        private static double Duration(string option,double fallback)
        {
            string value=Environment.GetCommandLineArgs().FirstOrDefault(x=>x.StartsWith(option,StringComparison.Ordinal));
            double result=value==null?fallback:double.Parse(value.Substring(option.Length),System.Globalization.CultureInfo.InvariantCulture);
            if(double.IsNaN(result)||result<1||result>600)throw new ArgumentOutOfRangeException(option);return result;
        }
        private int VisibleBuildings()=>session.PoseFrame.Table("buildings").Values.Cast<LuaTable>().Count(row=>
        {
            if((row.Get("team")as string??"player")!="player"||!(row.Get("visual")is LuaTable visual)||!(visual.Get("visible")is bool visible)||!visible)return false;
            var b=row.Table("bounds");var center=TownValues.Vector(row.Table("position"))+(TownValues.Vector(b.Table("min"))+TownValues.Vector(b.Table("max")))*.5f;var point=session.CameraRig.Camera.WorldToViewportPoint(center);
            return point.z>0&&point.x>=.04f&&point.x<=.96f&&point.y>=.2f&&point.y<=.86f;
        });
        private float SpanFor(int wanted)
        {
            float best=24;int gap=int.MaxValue;
            for(float span=12;span<=60;span+=2)
            {
                session.CameraRig.Span=span;session.CameraRig.Apply();session.Advance(0);int d=Math.Abs(VisibleBuildings()-wanted);if(d<gap){gap=d;best=span;}
            }
            return best;
        }
        private IEnumerator Run()
        {
            yield return session.Initialize();
            if(!allowAutomaticCameras&&session.CameraRig.SceneSurface)session.CameraRig.SceneSurface.UseManualPresentation();
            string snapshotOption=Environment.GetCommandLineArgs().FirstOrDefault(x=>x.StartsWith("--town-acceptance-snapshot=",StringComparison.Ordinal));
            if(snapshotOption!=null)
            {
                string source=snapshotOption.Substring("--town-acceptance-snapshot=".Length);File.Copy(source,Path.Combine(output,"qa-input-snapshot.exact2.json"),true);
                var data=(LuaTable)ExactSaveCodec.Decode(File.ReadAllText(source)).Data;data["version"]=1L;yield return session.LoadSnapshot(ExactSaveCodec.Encode(data,1));
            }
            double captureSeconds=Duration("--town-acceptance-capture-seconds=",120),performanceSeconds=Duration("--town-acceptance-performance-seconds=",30);
            session.SetSpeed(1);session.SetPaused(false);long initialTick=session.Tick;
            var candidates=session.PoseFrame.Table("buildings").Values.Cast<LuaTable>().Where(row=>(row.Get("team")as string??"player")=="player").ToArray();
            var home=candidates.OrderByDescending(row=>candidates.Count(other=>(TownValues.Vector(row.Table("position"))-TownValues.Vector(other.Table("position"))).sqrMagnitude<400)).First();
            session.CameraRig.Focus=TownValues.Vector(home.Table("position"))+Vector3.up*.7f;session.CameraRig.Yaw=30;session.CameraRig.Pitch=40;
            int width=session.CameraRig.DisplayWidth,height=session.CameraRig.DisplayHeight;var target=new RenderTexture(width,height,24,RenderTextureFormat.ARGB32,RenderTextureReadWrite.sRGB);target.Create();var image=new Texture2D(width,height,TextureFormat.RGB24,false);var old=RenderTexture.active;session.InterfaceView.SetViewport(width,height,target);
            float small=SpanFor(7),large=SpanFor(12);session.CameraRig.Span=small;session.CameraRig.Apply();
            double warm=Time.realtimeSinceStartupAsDouble;
            while(Time.realtimeSinceStartupAsDouble-warm<10){session.Advance(Time.unscaledDeltaTime);TownOffscreenCapture.Render(session,target);yield return null;}
            bool trace=Environment.GetCommandLineArgs().Contains("--town-acceptance-trace-frames");
            bool pauseDiagnostic=Environment.GetCommandLineArgs().Contains("--town-acceptance-profile-paused");
            if(pauseDiagnostic)session.SetPaused(true);
            FrameTiming active=null;
            var traceRows=trace?new List<FrameTiming>():null;
            var phases=new Dictionary<string,List<double>>();
            session.PerformanceSample=(name,ms)=>
            {
                if(!phases.TryGetValue(name,out var list))phases[name]=list=new List<double>();
                list.Add(ms);
                if(active!=null)
                {
                    active.Phases.TryGetValue(name,out double previousPhase);
                    active.Phases[name]=previousPhase+ms;
                }
            };
            var timing=new List<double>();double start=Time.realtimeSinceStartupAsDouble,previous=start;
            Camera.onPreRender+=CountCameraRender;
            try
            {
                while(Time.realtimeSinceStartupAsDouble-start<performanceSeconds)
                {
                    double now=Time.realtimeSinceStartupAsDouble;
                    double interval=(now-previous)*1000;
                    timing.Add(interval);previous=now;
                    if(active!=null){active.IntervalMs=interval;traceRows.Add(active);}
                    if(trace)active=new FrameTiming{StartTick=session.Tick};
                    var cpu=System.Diagnostics.Stopwatch.StartNew();
                    session.Advance(Time.unscaledDeltaTime);
                    if(active!=null)active.Steps=session.Tick-active.StartTick;
                    session.PerformanceSample("advance-total",cpu.Elapsed.TotalMilliseconds);
                    cpu.Restart();
                    renderingExplicitly=true;
                    try{TownOffscreenCapture.Render(session,target);}
                    finally{renderingExplicitly=false;}
                    session.PerformanceSample("explicit-render-submit",cpu.Elapsed.TotalMilliseconds);
                    yield return null;
                }
            }
            finally{Camera.onPreRender-=CountCameraRender;}
            if(active!=null)
            {
                active.IntervalMs=(Time.realtimeSinceStartupAsDouble-previous)*1000;
                traceRows.Add(active);
                File.WriteAllText(Path.Combine(output,"frame-timing.json"),Newtonsoft.Json.JsonConvert.SerializeObject(traceRows));
            }
            if(pauseDiagnostic)session.SetPaused(false);
            if(explicitSceneRenders!=timing.Count||(!allowAutomaticCameras&&(automaticSceneRenders!=0||automaticOtherRenders!=0)))
                throw new InvalidOperationException("Unexpected camera render count in the offscreen benchmark.");
            session.PerformanceSample=null;var phaseSummary=phases.ToDictionary(x=>x.Key,x=>new{samples=x.Value.Count,averageMs=x.Value.Average(),p95Ms=x.Value.OrderBy(v=>v).ElementAt(Math.Min(x.Value.Count-1,(int)(x.Value.Count*.95))),maxMs=x.Value.Max()});
            timing.Sort();double p95=timing[Math.Min(timing.Count-1,(int)(timing.Count*.95))],p99=timing[Math.Min(timing.Count-1,(int)(timing.Count*.99))];
            File.WriteAllText(Path.Combine(output,"performance.json"),Newtonsoft.Json.JsonConvert.SerializeObject(new{uncapturedSeconds=performanceSeconds,width,height,virtualDisplayForLockedCapture=true,explicitOffscreenRendering=true,allowAutomaticCameras,automaticSceneRenders,automaticOtherRenders,explicitSceneRenders,phases=phaseSummary,frames=timing.Count,p95Milliseconds=p95,p99Milliseconds=p99,maxMilliseconds=timing[timing.Count-1],averageFps=1000/timing.Average(),managedBytes=GC.GetTotalMemory(false),residentBytes=ResidentBytes(),residentBytesFallback="external OS process sampling when unsupported",medianMilliseconds=timing[timing.Count/2],sourceDisplaySpeed=session.DisplaySpeed,smallSpan=small,largeSpan=large,startingVSyncCount,vSyncCount=QualitySettings.vSyncCount,targetFrameRate=Application.targetFrameRate,pauseDiagnostic,platform=Application.platform.ToString(),device=SystemInfo.graphicsDeviceName},Newtonsoft.Json.Formatting.Indented));
            long captureStartTick=session.Tick;double videoStart=Time.realtimeSinceStartupAsDouble,next=videoStart;int count=0;bool wide=false;
            int targetCaptureRate=highDefinition?30:15;
            bool saveWideReference=highDefinition;
            try
            {
                while(Time.realtimeSinceStartupAsDouble-videoStart<captureSeconds)
                {
                    double now=Time.realtimeSinceStartupAsDouble;
                    if(!wide&&now-videoStart>=captureSeconds*.5){wide=true;session.CameraRig.Span=large;session.CameraRig.Apply();}
                    session.Advance(Time.unscaledDeltaTime);TownOffscreenCapture.Render(session,target);yield return new WaitForEndOfFrame();
                    now=Time.realtimeSinceStartupAsDouble;if(now<next)continue;next=now+1d/targetCaptureRate;
                    RenderTexture.active=target;image.ReadPixels(new Rect(0,0,width,height),0,0);image.Apply();
                    if(count==0&&image.GetPixels32().Where((pixel,i)=>i%97==0).Select(pixel=>((int)pixel.r<<16)|((int)pixel.g<<8)|pixel.b).Distinct().Take(9).Count()<9)throw new InvalidOperationException("Offscreen capture is uniform; visual recording is invalid.");
                    if(highDefinition&&(count==0||wide&&saveWideReference))
                    {
                        File.WriteAllBytes(Path.Combine(output,wide?"overview.png":"town.png"),image.EncodeToPNG());
                        if(wide)saveWideReference=false;
                    }
                    var selection=session.PoseFrame.Table("visualSelection");
                    string name=count.ToString("D5")+".jpg";File.WriteAllBytes(Path.Combine(output,name),image.EncodeToJPG(95));captures.Add(new{name,seconds=now-videoStart,tick=session.Tick,span=session.CameraRig.Span,visibleBuildings=VisibleBuildings(),renderWidth=selection.Integer("renderWidth"),renderHeight=selection.Integer("renderHeight")});count++;
                    if(count%10==0)File.WriteAllText(Path.Combine(output,"index.json"),Newtonsoft.Json.JsonConvert.SerializeObject(captures));
                }
            }
            finally{session.PerformanceSample=null;session.InterfaceView.SetViewport(width,height,null);RenderTexture.active=old;target.Release();Destroy(target);Destroy(image);}
            session.Authority.Check();File.WriteAllText(Path.Combine(output,"final-snapshot.exact2.json"),session.Authority.Snapshot());File.WriteAllText(Path.Combine(output,"index.json"),Newtonsoft.Json.JsonConvert.SerializeObject(captures));
            File.WriteAllText(Path.Combine(output,"result.json"),Newtonsoft.Json.JsonConvert.SerializeObject(new{passed=false,renderCapturePassed=true,ordinarySkinRefresh=true,sourceStateExact=false,externalSourceComparisonPending=true,capturedSeconds=Time.realtimeSinceStartupAsDouble-videoStart,count,initialTick,captureStartTick,finalTick=session.Tick,ordinaryHud=true,qaSnapshotProvided=snapshotOption!=null,requestedCaptureSeconds=captureSeconds,explicitOffscreenSceneAndHud=true,targetCaptureRate,captureFormat="JPEG95",ordinaryQualitySelection=true,sourceDisplaySpeed=session.DisplaySpeed,p95UncapturedMilliseconds=p95,fullMigrationAccepted=false},Newtonsoft.Json.Formatting.Indented));
        }
    }
}
