// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Text.RegularExpressions;
using MerchantKnights.Core;
using MerchantKnights.Runtime;
using NUnit.Framework;
using UnityEngine;
using UnityEngine.TestTools;

namespace MerchantKnights.Tests
{
    public sealed class TownInteractionTests
    {
        private const BindingFlags InstancePrivate=BindingFlags.Instance|BindingFlags.NonPublic;
        private static T PrivateField<T>(object target,string name)
            =>(T)target.GetType().GetField(name,InstancePrivate).GetValue(target);
        private sealed class MemoryFiles:ISaveFiles
        {
            public readonly Dictionary<string,string> Data=new Dictionary<string,string>();
            public bool Exists(string name)=>Data.ContainsKey(name);public string Read(string name)=>Data[name];public void Write(string name,string value)=>Data[name]=value;
        }
        private static void Complete(IEnumerator routine)
        {
            while(routine.MoveNext())
            {
                if(routine.Current is IEnumerator nested)Complete(nested);
                else Assert.That(routine.Current,Is.Null,"Same-town resources must already be cached for this edit-mode restore.");
            }
        }
        [Test]public void SaveLoadRestoresOriginalSessionCameraAndSlotIndexWithoutChangingEarlierGeneration()
        {
            var root=new GameObject("TownSaveTest");var session=root.AddComponent<TownSession>();session.AutoStart=false;
            var camera=new GameObject("Camera").AddComponent<Camera>();var rig=camera.gameObject.AddComponent<TownCameraRig>();rig.Camera=camera;session.CameraRig=rig;
            var files=new MemoryFiles();session.ConfigureStorage(files);
            try
            {
                session.InitializeSynchronously();for(int i=0;i<100;i++)session.Advance(.1);
                rig.Focus=new Vector3(40,3,64);rig.Span=17;rig.Yaw=210;rig.Pitch=47;rig.Apply();session.Save("quick");
                string first=files.Data[GenerationSaveStore.Filename("save-quick",1)];
                var saved=(LuaTable)ExactSaveCodec.Decode(first).Data;
                Assert.That(saved.Table("camera").Get("yaw"),Is.EqualTo(210d));
                var store=new GenerationSaveStore(files);Assert.That(((LuaTable)store.Read("slots").Envelope.Data).Table("slots").Get("latest"),Is.EqualTo("quick"));
                for(int i=0;i<20;i++)session.Advance(.1);rig.Focus=Vector3.zero;rig.Yaw=0;rig.Span=100;rig.Apply();
                Complete(session.Load());Assert.That(session.Tick,Is.EqualTo(100));Assert.That(session.Ready,Is.True);Assert.That(session.Paused,Is.False);
                Assert.That(rig.Focus,Is.EqualTo(new Vector3(40,3,64)));Assert.That(rig.Span,Is.EqualTo(17));Assert.That(rig.Yaw,Is.EqualTo(210));Assert.That(rig.Pitch,Is.EqualTo(47));
                using var expected=new LuaAuthority(Resources.Load<TextAsset>("LegacyAuthority.lua").text,true);expected.RestoreSnapshot(first);
                for(int i=0;i<100;i++)session.Advance(.1);expected.Step(100);
                Assert.That(session.Authority.Snapshot(),Is.EqualTo(expected.Snapshot()),"Loaded town must continue the entire original world/actors/cargo session.");
                session.Save("quick");Assert.That(files.Data[GenerationSaveStore.Filename("save-quick",1)],Is.EqualTo(first));Assert.That(store.Read("save-quick").Envelope.Generation,Is.EqualTo(2));
            }
            finally{UnityEngine.Object.DestroyImmediate(root);UnityEngine.Object.DestroyImmediate(camera.gameObject);}
        }
        [Test]public void CameraUsesOriginalStopsAndPixelDragAndPreservesFocusWhenZoomClamps()
        {
            var root=new GameObject("CameraMathTest");var camera=root.AddComponent<Camera>();var rig=root.AddComponent<TownCameraRig>();rig.Camera=camera;
            try
            {
                rig.Yaw=30;rig.Step(1);Assert.That(rig.Yaw,Is.EqualTo(90));rig.Step(-1);Assert.That(rig.Yaw,Is.EqualTo(30));
                rig.Yaw=330;rig.Step(1);Assert.That(rig.Yaw,Is.EqualTo(0));
                rig.Pitch=32;rig.Rotate(new Vector2(20,-10),2);Assert.That(rig.Yaw,Is.EqualTo(356.5f));Assert.That(rig.Pitch,Is.EqualTo(33));
                rig.Span=30;rig.Apply();var focus=rig.Focus;rig.Pan(new Vector2(300,300),new Vector2(340,300),(_,__)=>0);
                Assert.That((rig.Focus-focus).sqrMagnitude,Is.GreaterThan(.001f));Assert.That(rig.Focus.y,Is.EqualTo(focus.y));
                focus=rig.Focus;rig.Zoom(.00001f);Assert.That(rig.Span,Is.EqualTo(6));rig.Zoom(1000);Assert.That(rig.Span,Is.EqualTo(250));Assert.That(rig.Focus,Is.EqualTo(focus));
            }
            finally{UnityEngine.Object.DestroyImmediate(root);}
        }
        [Test]public void LoadingValidSlotRestoresTheSessionAfterAnUpdateFailure()
        {
            var root=new GameObject("TownSaveRecovery");
            var session=root.AddComponent<TownSession>();session.AutoStart=false;
            var files=new MemoryFiles();session.ConfigureStorage(files);
            try
            {
                session.InitializeSynchronously();session.Save("quick");
                string saved=files.Data[GenerationSaveStore.Filename("save-quick",1)];
                LogAssert.Expect(LogType.Exception,new Regex("Injected town presentation failure"));
                session.PerformanceSample=(_,__)=>throw new InvalidOperationException("Injected town presentation failure");
                typeof(TownSession).GetMethod("Update",InstancePrivate).Invoke(session,null);
                session.PerformanceSample=null;
                Assert.That(session.Failure,Does.Contain("Injected town presentation failure"));
                Assert.That(session.Paused,Is.True);
                Assert.Throws<InvalidOperationException>(()=>Complete(session.Load("2")));
                Assert.That(session.Failure,Is.Not.Null);
                Complete(session.Load("quick"));
                Assert.That(session.Failure,Is.Null);
                Assert.That(session.Ready,Is.True);
                Assert.That(session.Paused,Is.False);
                session.Advance(.1);
                Assert.That(session.Tick,Is.EqualTo(1));
                Assert.That(files.Data[GenerationSaveStore.Filename("save-quick",1)],Is.EqualTo(saved));
            }
            finally{UnityEngine.Object.DestroyImmediate(root);}
        }
        [UnityTest]public IEnumerator RestoreYieldsWhileARequiredCarrierModelIsAlreadyInFlight()
        {
            var root=new GameObject("TownRestoreInFlight");
            var session=root.AddComponent<TownSession>();session.AutoStart=false;
            session.ConfigureStorage(new MemoryFiles());
            try
            {
                session.InitializeSynchronously();session.Save("quick");
                var vm=PrivateField<NativeLuaState>(session.Authority,"vm");
                string path=vm.Execute(@"local skin=require('scheme1.SkinnedActors')
local _,frames=skin.LodPose(skin.Definition('utSerf'),{mode='walk'},0)
local path=assert(frames[1]).model
for i=1,20 do
 local name,paths=debug.getupvalue(__mk_far.ResourcesReady,i)
 if name=='readyPaths'then assert(paths['Model:'..path]);paths['Model:'..path]=nil;return path end
end
error('Missing original resource readiness table')");
                string key="Model:"+path;
                var request=new LuaTable{{"kind","Model"},{"path",path},{"key",key}};
                var resources=PrivateField<TownActorResources>(session,"actorResources");
                Assert.That(resources.Begin(request),Is.True);
                // Own the completion outside LoadSnapshot, exactly as a previous
                // frame's resource coroutine would while the save is loading.
                var operations=new Stack<IEnumerator>();operations.Push(session.Load("quick"));
                bool NextFrame(out object wait)
                {
                    wait=null;
                    while(operations.Count>0)
                    {
                        var op=operations.Peek();
                        if(!op.MoveNext()){(operations.Pop() as IDisposable)?.Dispose();continue;}
                        if(op.Current is IEnumerator nested){operations.Push(nested);continue;}
                        wait=op.Current;
                        return true;
                    }
                    return false;
                }
                try
                {
                    int waitingFrames=0;
                    for(int i=0;i<180&&waitingFrames<2;i++)
                    {
                        Assert.That(NextFrame(out var wait),Is.True);
                        if(wait is AsyncOperation resource)
                        {
                            while(!resource.isDone)yield return null;
                            waitingFrames=0;
                        }
                        else
                        {
                            Assert.That(wait,Is.Null);
                            // Individual Unity loads can also yield a null frame.
                            // Count only frames with the held source request outstanding.
                            var requests=TownActorResources.Requests(session.PoseFrame).ToArray();
                            waitingFrames=requests.Length==1&&(string)requests[0].Get("key")==key?waitingFrames+1:0;
                            yield return null;
                        }
                    }
                    Assert.That(waitingFrames,Is.EqualTo(2));
                    Assert.That(session.Ready,Is.False);
                    resources.LoadSynchronously(request);
                    for(int i=0;i<180&&NextFrame(out var wait);i++)
                    {
                        if(wait is AsyncOperation resource)while(!resource.isDone)yield return null;
                        else{Assert.That(wait,Is.Null);yield return null;}
                    }
                    Assert.That(operations,Is.Empty);
                }
                finally{while(operations.Count>0)(operations.Pop() as IDisposable)?.Dispose();}
                Assert.That(session.Ready,Is.True);
                Assert.That(session.Failure,Is.Null);
            }
            finally{UnityEngine.Object.DestroyImmediate(root);}
        }
        [Test]public void CanceledTouchesDoNotPlaceBuildingsAndClearProvisionalStrokes()
        {
            var root=new GameObject("TownCanceledTouch");
            var session=root.AddComponent<TownSession>();session.AutoStart=false;session.EnableOriginalInterface=true;
            var camera=root.AddComponent<Camera>();
            var rig=root.AddComponent<TownCameraRig>();rig.Camera=camera;session.CameraRig=rig;
            var target=new RenderTexture(1280,720,24);camera.targetTexture=target;
            try
            {
                session.InitializeSynchronously();
                var input=root.GetComponent<TownInput>();input.OverInterface=null;
                var process=typeof(TownInput).GetMethod("ProcessTouches",InstancePrivate);
                void Frame(params Touch[] ts)=>process.Invoke(input,new object[]{ts.Length,new Func<int,Touch>(i=>ts[i])});
                Touch At(int id,TouchPhase phase,Vector2 point)=>new Touch{fingerId=id,phase=phase,position=point};
                var vm=PrivateField<NativeLuaState>(session.Authority,"vm");
                Vector2 Point(string kind,string name)
                {
                    string choice=vm.Execute("local N=require('scheme1.NativeSession');local s=__mk_session;"
                        +"for y=1,s.authority.height do for x=1,s.authority.width do if N.Preview(s,{kind='"+kind+"',value='"+name+"'},x,y)then return x..','..y end end end;error('No valid placement')");
                    var cell=choice.Split(',');
                    float size=TownValues.Number(session.InterfaceView.Extra.Get("cell"));
                    float x=int.Parse(cell[0])*size,z=int.Parse(cell[1])*size;
                    rig.Focus=new Vector3(x,(float)session.Authority.Ground(x,z),z);rig.Span=20;rig.Apply();
                    return rig.DisplayPoint(rig.Focus);
                }
                session.InterfaceView.Invoke("placeBuilding","htWoodcutters");
                Vector2 point=Point("build","htWoodcutters");
                string before=session.Authority.Snapshot();
                Frame(At(1,TouchPhase.Began,point));Frame(At(1,TouchPhase.Canceled,point));
                Assert.That(session.Authority.Snapshot(),Is.EqualTo(before));
                Frame(At(1,TouchPhase.Began,point),At(2,TouchPhase.Began,point+Vector2.right*40));
                Frame(At(1,TouchPhase.Canceled,point),At(2,TouchPhase.Ended,point+Vector2.right*40));
                Assert.That(session.Authority.Snapshot(),Is.EqualTo(before));
                Frame(At(3,TouchPhase.Began,point));Frame(At(3,TouchPhase.Ended,point));
                Assert.That(session.Authority.Snapshot(),Is.Not.EqualTo(before));

                session.InterfaceView.Invoke("placeRoad","stone");point=Point("road","stone");
                before=session.Authority.Snapshot();
                Frame(At(4,TouchPhase.Began,point));
                Assert.That(vm.Execute("return tostring(__mk_presentation.State().roadStroke~=nil)"),Is.EqualTo("true"));
                Frame(At(4,TouchPhase.Canceled,point));
                Assert.That(vm.Execute("return tostring(__mk_presentation.State().roadStroke~=nil)"),Is.EqualTo("false"));
                Assert.That(session.Authority.Snapshot(),Is.EqualTo(before));
                Frame(At(5,TouchPhase.Began,point));
                typeof(TownInput).GetMethod("OnApplicationFocus",InstancePrivate).Invoke(input,new object[]{false});
                Assert.That(vm.Execute("return tostring(__mk_presentation.State().roadStroke~=nil)"),Is.EqualTo("false"));
            }
            finally{camera.targetTexture=null;UnityEngine.Object.DestroyImmediate(root);UnityEngine.Object.DestroyImmediate(target);}
        }
    }
}
