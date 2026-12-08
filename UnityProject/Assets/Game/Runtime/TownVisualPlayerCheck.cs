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
    // Opt-in real player-frame evidence. Does not change ordinary game launches.
    public sealed class TownVisualPlayerCheck:MonoBehaviour
    {
        private string output;private TownSession session;private int firstFrame,lastFrame;private bool professions;private string snapshotPath,selection;private int renderedFrames;
        private readonly List<object> records=new List<object>();
        private void Awake()
        {
            string option=System.Environment.GetCommandLineArgs().FirstOrDefault(x=>x.StartsWith("--town-visual-check=",StringComparison.Ordinal));
            if(option==null){enabled=false;return;}
            TownActorLines.CaptureDiagnostics=true;
            output=Path.GetFullPath(option.Substring("--town-visual-check=".Length));Directory.CreateDirectory(output);
            professions=System.Environment.GetCommandLineArgs().Contains("--town-visual-professions");
            snapshotPath=Environment.GetCommandLineArgs().FirstOrDefault(x=>x.StartsWith("--town-visual-snapshot=",StringComparison.Ordinal))?.Substring("--town-visual-snapshot=".Length);
            selection=Environment.GetCommandLineArgs().FirstOrDefault(x=>x.StartsWith("--town-visual-selection=",StringComparison.Ordinal))?.Substring("--town-visual-selection=".Length);
            session=GetComponent<TownSession>();session.CameraRig.DisplaySizeOverride=new Vector2Int(1280,720);session.AutoStart=false;session.BundledReview=true;session.EnableOriginalInterface=false;session.enabled=false;
            var input=GetComponent<TownInput>();if(input)input.enabled=false;
        }
        private IEnumerator Start()
        {
            var stack=new Stack<IEnumerator>();stack.Push(Run());
            while(stack.Count>0)
            {
                bool moved=false;object next=null;Exception failure=null;
                try{moved=stack.Peek().MoveNext();if(moved)next=stack.Peek().Current;}catch(Exception error){failure=error;}
                if(failure!=null){File.WriteAllText(Path.Combine(output,"result.json"),Newtonsoft.Json.JsonConvert.SerializeObject(new{passed=false,error=failure.ToString()}));Debug.LogException(failure);Application.Quit(1);yield break;}
                if(!moved){stack.Pop();continue;}if(next is IEnumerator nested){stack.Push(nested);continue;}yield return next;
            }
            Application.Quit(0);
        }
        private IEnumerator Run()
        {
            yield return session.Initialize();
            if(snapshotPath!=null)
            {
                File.Copy(snapshotPath,Path.Combine(output,"qa-input-snapshot.exact2.json"),true);
                var data=(LuaTable)ExactSaveCodec.Decode(File.ReadAllText(snapshotPath)).Data;data["version"]=1L;
                yield return session.LoadSnapshot(ExactSaveCodec.Encode(data,1));
            }
            session.SetPaused(false);session.SetSpeed(1);firstFrame=Time.frameCount;
            File.WriteAllText(Path.Combine(output,"initial-snapshot.exact2.json"),session.Authority.Snapshot());
            foreach(var skin in session.GetComponentsInChildren<SkinnedMeshRenderer>())
                if(skin.forceMatrixRecalculationPerRender)throw new InvalidOperationException("Player test must use ordinary skin refresh.");
            long initialTick=session.Tick;
            string preroll=Environment.GetCommandLineArgs().FirstOrDefault(x=>x.StartsWith("--town-visual-preroll-ticks=",StringComparison.Ordinal));
            int prerollTicks=preroll==null?0:int.Parse(preroll.Substring("--town-visual-preroll-ticks=".Length));if(prerollTicks<0||prerollTicks>10000)throw new ArgumentOutOfRangeException("--town-visual-preroll-ticks");
            long preTarget=initialTick+prerollTicks;while(session.Tick<preTarget){session.Advance(SimulationClock.WallStepSeconds);yield return null;}
            var world=((LuaTable)ExactSaveCodec.Decode(session.Authority.Snapshot()).Data).Table("world");
            if(professions)
            {
                var cases=session.PoseFrame.Table("units").GroupBy(x=>{var row=(LuaTable)x.Value;return row.Get("role")+"|"+row.Get("buildingKind")+"|"+row.Get("mode")+"|"+row.Table("animation").Get("clip");})
                    .OrderBy(x=>x.Key.Contains("|dine|")?0:x.Key.Contains("|work|")?1:x.Key.Contains("|rest|")?2:3).ThenBy(x=>x.Key,StringComparer.Ordinal).SelectMany(group=>
                    {
                        // An explicit id must select that actual live unit even when
                        // it is not the first actor sharing role/mode/clip.
                        var exact=group.Where(entry=>selection!=null&&selection.Split(';').Contains(entry.Key.ToString())).ToArray();
                        return (exact.Length>0?exact:group.Take(1)).Select(entry=>new{Key=group.Key,Id=(long)entry.Key});
                    }).ToArray();
                foreach(var item in cases)
                {
                    if(selection!=null&&!selection.Split(';').Any(part=>item.Key.IndexOf(part,StringComparison.OrdinalIgnoreCase)>=0||item.Id.ToString()==part))continue;
                    if(!session.PoseFrame.Table("units").ContainsKey(item.Id))continue;
                    var original=(LuaTable)world.Table("units")[item.Id];long building=original.Get("inBuildingId")is long inside?inside:original.Get("workplaceId")is long workplace?workplace:0;
                    if(building>0)session.InspectBuilding(building);
                    string framesOption=Environment.GetCommandLineArgs().FirstOrDefault(x=>x.StartsWith("--town-visual-frames=",StringComparison.Ordinal));
                    int frames=framesOption==null?90:int.Parse(framesOption.Substring("--town-visual-frames=".Length));if(frames<2||frames>3600)throw new ArgumentOutOfRangeException("--town-visual-frames");
                    string yawOption=Environment.GetCommandLineArgs().FirstOrDefault(x=>x.StartsWith("--town-visual-yaw=",StringComparison.Ordinal));
                    string pitchOption=Environment.GetCommandLineArgs().FirstOrDefault(x=>x.StartsWith("--town-visual-pitch=",StringComparison.Ordinal));
                    float yaw=yawOption==null?30:float.Parse(yawOption.Substring("--town-visual-yaw=".Length),System.Globalization.CultureInfo.InvariantCulture);
                    float pitch=pitchOption==null?55:float.Parse(pitchOption.Substring("--town-visual-pitch=".Length),System.Globalization.CultureInfo.InvariantCulture);
                    if(float.IsNaN(yaw)||float.IsInfinity(yaw)||float.IsNaN(pitch)||pitch<0||pitch>89)throw new ArgumentOutOfRangeException("Visual capture camera angles");
                    yield return Record(item.Id,"profession-"+records.Count.ToString("D3"),yaw,pitch,frames);
                }
            }
            else
            {
                long baker=1731,building=((LuaTable)world.Table("units")[baker]).Integer("workplaceId");session.InspectBuilding(building);
                yield return Record(baker,"baker",30,65,180);
                long carrier=(long)session.PoseFrame.Table("units").First(x=>((LuaTable)x.Value).Get("carry")is string&&((LuaTable)x.Value).Get("role")as string=="utSerf").Key;
                yield return Record(carrier,"carrier",110,25,180);
            }
            session.Authority.Check();lastFrame=Time.frameCount;
            if(renderedFrames==0||lastFrame-firstFrame<renderedFrames)throw new InvalidOperationException("Capture did not advance actual player frames.");
            File.WriteAllText(Path.Combine(output,"final-snapshot.exact2.json"),session.Authority.Snapshot());
            // Compare in an external source process after releasing the rendered
            // town, rather than retaining another complete authority VM here.
            File.WriteAllText(Path.Combine(output,"result.json"),Newtonsoft.Json.JsonConvert.SerializeObject(new{passed=false,renderCapturePassed=true,firstFrame,lastFrame,initialTick,finalTick=session.Tick,initialSnapshot="initial-snapshot.exact2.json",qaSnapshotProvided=snapshotPath!=null,prerollTicks,cases=records,ordinarySkinRefresh=true,sourceStateExact=false,externalSourceComparisonPending=true,fullMigrationAccepted=false},Newtonsoft.Json.Formatting.Indented));
            Debug.Log("TOWN_VISUAL_PLAYER_CHECK_PASS "+output);
        }
        private IEnumerator Record(long unit,string label,float yaw,float pitch,int count)
        {
            var camera=session.CameraRig.Camera;var rig=session.CameraRig;
            string spanOption=Environment.GetCommandLineArgs().FirstOrDefault(x=>x.StartsWith("--town-visual-span=",StringComparison.Ordinal));
            float span=spanOption==null?3:float.Parse(spanOption.Substring("--town-visual-span=".Length),System.Globalization.CultureInfo.InvariantCulture);
            if(float.IsNaN(span)||float.IsInfinity(span)||span<3||span>250)throw new ArgumentOutOfRangeException("--town-visual-span");
            rig.Span=span;rig.SideInset=0;rig.Yaw=yaw;rig.Pitch=pitch;
            string directory=Path.Combine(output,label+"-frames");Directory.CreateDirectory(directory);
            var target=RenderTexture.GetTemporary(1280,720,24,RenderTextureFormat.ARGB32,RenderTextureReadWrite.sRGB);var previous=RenderTexture.active;var image=new Texture2D(1280,720,TextureFormat.RGB24,false);
            try
            {
                camera.targetTexture=target;camera.aspect=1280f/720;
                var samples=new List<object>();
                for(int i=0;i<count;i++)
                {
                    session.Advance(1d/30);var row=(LuaTable)session.PoseFrame.Table("units")[unit];rig.Focus=TownValues.Vector(row.Table("position"))+Vector3.up*.85f;rig.Apply();
                    yield return null;renderedFrames++;
                    session.DistantView.DrawForCamera(camera);camera.Render();RenderTexture.active=target;image.ReadPixels(new Rect(0,0,1280,720),0,0);image.Apply();File.WriteAllBytes(Path.Combine(directory,i.ToString("D4")+".png"),image.EncodeToPNG());
                    if(i%15==0)
                    {
                        var actorRigRoot=session.transform.Find("Unit-"+unit+"/OriginalRig");var model=actorRigRoot?actorRigRoot.GetComponent<UrhoImportedModel>():null;
                        var bones=model?model.Bones.Where(b=>b.name=="ToolSocketR"||b.name=="ToolSocketL"||b.name=="mixamorig:RightHand"||b.name=="mixamorig:LeftHand").Select(b=>new{name=b.name,position=new[]{b.position.x,b.position.y,b.position.z},localRotation=new[]{b.localRotation.x,b.localRotation.y,b.localRotation.z,b.localRotation.w}}).ToArray():null;
                        var layers=row.Table("animation").Table("layers").Values.Cast<LuaTable>().Select(l=>new{file=l.Get("file"),time=l.Get("time"),weight=l.Get("weight"),layer=l.Get("layer")}).ToArray();
                        samples.Add(new{i,tick=session.Tick,role=row.Get("role"),building=row.Get("buildingKind"),mode=row.Get("mode"),clip=row.Table("animation").Get("clip"),nearVisible=row.Get("nearVisible"),wantsNear=row.Get("wantsNear"),layers,bones,sourceLines=TownActorLines.Diagnostic(unit),cameraYaw=rig.Yaw,cameraPitch=rig.Pitch,cameraSpan=rig.Span,cameraEye=new[]{camera.transform.position.x,camera.transform.position.y,camera.transform.position.z},cameraRotation=new[]{camera.transform.rotation.x,camera.transform.rotation.y,camera.transform.rotation.z,camera.transform.rotation.w}});
                    }
                }
                records.Add(new{unit,label,frames=count,samples});File.WriteAllText(Path.Combine(output,"index.json"),Newtonsoft.Json.JsonConvert.SerializeObject(records,Newtonsoft.Json.Formatting.Indented));
            }
            finally{camera.targetTexture=null;RenderTexture.active=previous;RenderTexture.ReleaseTemporary(target);Destroy(image);}
        }
    }
}
