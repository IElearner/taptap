// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.IO;
using MerchantKnights.Runtime;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;

namespace MerchantKnights.Editor
{
    public static class CaptureTownScene
    {
        public static void Run()
        {
            PrepareTownCatalog.Run();
            var previousSpace=PlayerSettings.colorSpace;
            try
            {
                PlayerSettings.colorSpace=ColorSpace.Linear;
                EditorSceneManager.NewScene(NewSceneSetup.EmptyScene,NewSceneMode.Single);
                var camera=new GameObject("TownCamera").AddComponent<Camera>();camera.clearFlags=CameraClearFlags.SolidColor;camera.backgroundColor=new Color(.36f,.40f,.30f);camera.allowHDR=false;
                var rig=camera.gameObject.AddComponent<TownCameraRig>();rig.Camera=camera;
                var game=new GameObject("TownSession").AddComponent<TownSession>();game.CameraRig=rig;
                var input=game.gameObject.AddComponent<TownInput>();input.Session=game;input.Rig=rig;
                Directory.CreateDirectory("Assets/Game/Scenes");EditorSceneManager.SaveScene(EditorSceneManager.GetActiveScene(),"Assets/Game/Scenes/Town.unity");
                game.InitializeSynchronously();
                string output=Path.GetFullPath(Path.Combine(Application.dataPath,"../../../Captures/Town"));Directory.CreateDirectory(output);
                Capture(camera,output+"/formal-peace-seed17-tick0.png");
                for(int i=0;i<100;i++)game.Advance(.1);
                game.Authority.Check();
                Capture(camera,output+"/formal-peace-seed17-tick100.png");
                File.WriteAllText(output+"/integration.json","{\"tick\":"+game.Tick+",\"buildings\":"+game.BuildingCount+",\"actors\":"+game.ActorCount+",\"terrainVertices\":"+game.Terrain.VertexCount+",\"visualAcceptance\":\"pending; live town integration only\"}\n");
                Debug.Log("TOWN_INTEGRATION_CAPTURE_PASS tick="+game.Tick+" buildings="+game.BuildingCount+" actors="+game.ActorCount);
                UnityEngine.Object.DestroyImmediate(game.gameObject);
            }
            finally{PlayerSettings.colorSpace=previousSpace;}
        }
        private static void Capture(Camera camera,string file)
        {
            var target=RenderTexture.GetTemporary(1280,960,24,RenderTextureFormat.ARGB32,RenderTextureReadWrite.sRGB);
            var previous=RenderTexture.active;var image=new Texture2D(1280,960,TextureFormat.RGB24,false);
            try{camera.targetTexture=target;camera.aspect=1280f/960;camera.Render();RenderTexture.active=target;image.ReadPixels(new Rect(0,0,1280,960),0,0);image.Apply();File.WriteAllBytes(file,image.EncodeToPNG());}
            finally{camera.targetTexture=null;RenderTexture.active=previous;RenderTexture.ReleaseTemporary(target);UnityEngine.Object.DestroyImmediate(image);}
        }
    }
}
