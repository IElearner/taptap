// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.IO;
using System.Linq;
using MerchantKnights.Core;
using MerchantKnights.Runtime;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;

namespace MerchantKnights.Editor
{
    public static class CaptureProductionMotion
    {
        public static void Run()
        {
            PrepareTownCatalog.Run();var space=PlayerSettings.colorSpace;TownSession session=null;
            try
            {
                PlayerSettings.colorSpace=ColorSpace.Linear;EditorSceneManager.NewScene(NewSceneSetup.EmptyScene,NewSceneMode.Single);
                var camera=new GameObject("ProductionCamera").AddComponent<Camera>();camera.clearFlags=CameraClearFlags.SolidColor;camera.backgroundColor=new Color(.36f,.40f,.30f);camera.allowHDR=false;
                var rig=camera.gameObject.AddComponent<TownCameraRig>();rig.Camera=camera;
                session=new GameObject("ProductionMotionTown").AddComponent<TownSession>();session.AutoStart=false;session.BundledReview=true;session.CameraRig=rig;session.InitializeSynchronously();
                // Editor executeMethod loops stay in one Unity frame. Unlike normal player
                // updates, Camera.Render alone reuses the skin palette unless explicitly refreshed.
                foreach(var skin in session.GetComponentsInChildren<SkinnedMeshRenderer>())skin.forceMatrixRecalculationPerRender=true;
                string output=Path.GetFullPath(Path.Combine(Application.dataPath,"../../../Captures/ProductionMotionClose"));Directory.CreateDirectory(output);
                var world=((LuaTable)ExactSaveCodec.Decode(session.Authority.Snapshot()).Data).Table("world");
                long baker=1731;long building=((LuaTable)world.Table("units")[baker]).Integer("workplaceId");
                session.InspectBuilding(building);
                rig.Pitch=65;rig.Yaw=30;
                Record(session,camera,rig,baker,output+"/baker-frames",180);
                var carrier=session.PoseFrame.Table("units").First(x=>((LuaTable)x.Value).Get("carry")is string&&((LuaTable)x.Value).Get("role")as string=="utSerf");
                rig.Pitch=25;rig.Yaw=110;Record(session,camera,rig,(long)carrier.Key,output+"/carrier-frames",180);
                session.Authority.Check();File.WriteAllText(output+"/capture.json","{\"sourceCheckpointTick\":577000,\"finalTick\":"+session.Tick+",\"bakerId\":"+baker+",\"carrierId\":"+carrier.Key+",\"framesPerShot\":180,\"fps\":30,\"wallSpeed\":1,\"fullVisualAcceptance\":false}\n");
                Debug.Log("PRODUCTION_MOTION_CAPTURE_PASS "+output);
            }
            finally{if(session)UnityEngine.Object.DestroyImmediate(session.gameObject);PlayerSettings.colorSpace=space;}
        }
        private static void Record(TownSession session,Camera camera,TownCameraRig rig,long unit,string directory,int count)
        {
            Directory.CreateDirectory(directory);var target=RenderTexture.GetTemporary(1280,720,24,RenderTextureFormat.ARGB32,RenderTextureReadWrite.sRGB);var previous=RenderTexture.active;var image=new Texture2D(1280,720,TextureFormat.RGB24,false);
            try
            {
                camera.targetTexture=target;camera.aspect=1280f/720;rig.Span=3f;rig.SideInset=0;
                for(int i=0;i<count;i++)
                {
                    if(i>0)session.Advance(1d/30);var row=(LuaTable)session.PoseFrame.Table("units")[unit];rig.Focus=TownValues.Vector(row.Table("position"))+Vector3.up*.85f;rig.Apply();
                    foreach(var skin in session.GetComponentsInChildren<SkinnedMeshRenderer>())skin.forceMatrixRecalculationPerRender=true;
                    camera.Render();RenderTexture.active=target;image.ReadPixels(new Rect(0,0,1280,720),0,0);image.Apply();File.WriteAllBytes(Path.Combine(directory,i.ToString("D4")+".png"),image.EncodeToPNG());
                }
            }
            finally{camera.targetTexture=null;RenderTexture.active=previous;RenderTexture.ReleaseTemporary(target);UnityEngine.Object.DestroyImmediate(image);}
        }
    }
}
