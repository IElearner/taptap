// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.IO;
using MerchantKnights.Runtime;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;

namespace MerchantKnights.Editor
{
    public static class CaptureReviewTown
    {
        public static void Run()
        {
            PrepareTownCatalog.Run();var space=PlayerSettings.colorSpace;TownSession session=null;
            try
            {
                PlayerSettings.colorSpace=ColorSpace.Linear;EditorSceneManager.NewScene(NewSceneSetup.EmptyScene,NewSceneMode.Single);
                var camera=new GameObject("ReviewCamera").AddComponent<Camera>();camera.clearFlags=CameraClearFlags.SolidColor;camera.backgroundColor=new Color(.36f,.40f,.30f);camera.allowHDR=false;
                var rig=camera.gameObject.AddComponent<TownCameraRig>();rig.Camera=camera;
                session=new GameObject("BundledReviewTown").AddComponent<TownSession>();session.AutoStart=false;session.BundledReview=true;session.CameraRig=rig;
                session.InitializeSynchronously();session.Authority.Check();
                if(session.Tick!=577000||session.ActorCount!=300||session.BuildingCount!=118)throw new InvalidOperationException("Bundled review integration counts differ from source.");
                bool refused=false;try{session.Save("quick");}catch(InvalidOperationException){refused=true;}if(!refused)throw new InvalidOperationException("Bundled review must never overwrite a personal slot.");
                string output=Path.GetFullPath(Path.Combine(Application.dataPath,"../../../Captures/Town"));Directory.CreateDirectory(output);
                Capture(camera,output+"/peace300-integration-overview.png");
                for(int i=0;i<10;i++)session.Advance(.1);session.Authority.Check();
                File.WriteAllText(output+"/peace300-integration.json","{\"passed\":true,\"tick\":"+session.Tick+",\"actors\":"+session.ActorCount+",\"buildings\":"+session.BuildingCount+",\"terrainVertices\":"+session.Terrain.VertexCount+",\"personalSaveRefused\":true,\"fullMigrationAccepted\":false,\"longTermAcceptance\":false}\n");
                Debug.Log("REVIEW_TOWN_INTEGRATION_PASS tick="+session.Tick+" people="+session.ActorCount+" buildings="+session.BuildingCount);
            }
            finally{if(session)UnityEngine.Object.DestroyImmediate(session.gameObject);PlayerSettings.colorSpace=space;}
        }
        private static void Capture(Camera camera,string path)
        {
            var target=RenderTexture.GetTemporary(1280,960,24,RenderTextureFormat.ARGB32,RenderTextureReadWrite.sRGB);var previous=RenderTexture.active;var image=new Texture2D(1280,960,TextureFormat.RGB24,false);
            try{camera.targetTexture=target;camera.aspect=1280f/960;camera.Render();RenderTexture.active=target;image.ReadPixels(new Rect(0,0,1280,960),0,0);image.Apply();File.WriteAllBytes(path,image.EncodeToPNG());}
            finally{camera.targetTexture=null;RenderTexture.active=previous;RenderTexture.ReleaseTemporary(target);UnityEngine.Object.DestroyImmediate(image);}
        }
    }
}
