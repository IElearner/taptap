// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections;
using System.Collections.Generic;
using System.IO;
using MerchantKnights.Core;
using MerchantKnights.Runtime;
using NUnit.Framework;
using UnityEngine;

namespace MerchantKnights.Tests
{
    public sealed class TownInteractionTests
    {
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
    }
}
