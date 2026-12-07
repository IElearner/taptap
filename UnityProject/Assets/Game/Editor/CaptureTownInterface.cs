// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.IO;
using System.Reflection;
using MerchantKnights.Core;
using MerchantKnights.Runtime;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.UIElements;

namespace MerchantKnights.Editor
{
    public static class CaptureTownInterface
    {
        private static void Repaint()
        {
            var type=typeof(VisualElement).Assembly.GetType("UnityEngine.UIElements.UIElementsRuntimeUtility");
            foreach(string name in new[]{"UpdateRuntimePanels","RepaintOffscreenPanels"})type.GetMethod(name,BindingFlags.Public|BindingFlags.NonPublic|BindingFlags.Static,null,Type.EmptyTypes,null).Invoke(null,null);
        }
        public static void Run()
        {
            PrepareTownCatalog.Run();PrepareOriginalUi.Run();var space=PlayerSettings.colorSpace;TownSession session=null;
            try
            {
                PlayerSettings.colorSpace=ColorSpace.Linear;EditorSceneManager.NewScene(NewSceneSetup.EmptyScene,NewSceneMode.Single);
                var camera=new GameObject("TownCamera").AddComponent<Camera>();camera.clearFlags=CameraClearFlags.SolidColor;camera.backgroundColor=new Color(.36f,.40f,.30f);camera.allowHDR=false;
                var rig=camera.gameObject.AddComponent<TownCameraRig>();rig.Camera=camera;
                session=new GameObject("TownInterfaceCapture").AddComponent<TownSession>();session.AutoStart=false;session.EnableOriginalInterface=true;session.CameraRig=rig;
                // Capture checks never load or overwrite the player's actual profile or slots.
                session.ConfigureStorage(new MemoryFiles());session.InitializeSynchronously();
                string output=Path.GetFullPath(Path.Combine(Application.dataPath,"../../../Captures/Interface"));Directory.CreateDirectory(output);
                Capture(session,camera,1920,1080,output+"/formal-desktop-1920x1080.png");Capture(session,camera,1280,960,output+"/formal-desktop.png");session.InterfaceView.OpenPage("build");Capture(session,camera,1280,960,output+"/build-desktop.png");session.InterfaceView.OpenPage("recruit");Capture(session,camera,844,390,output+"/recruit-mobile-landscape.png");Capture(session,camera,390,844,output+"/recruit-mobile.png");
                session.Authority.Check();Debug.Log("ORIGINAL_TOWN_INTERFACE_CAPTURE_PASS "+output);
            }
            finally{if(session)UnityEngine.Object.DestroyImmediate(session.gameObject);PlayerSettings.colorSpace=space;}
        }
        private static void Capture(TownSession session,Camera camera,int width,int height,string path)
        {
            var target=RenderTexture.GetTemporary(width,height,24,RenderTextureFormat.ARGB32,RenderTextureReadWrite.sRGB);var previous=RenderTexture.active;var image=new Texture2D(width,height,TextureFormat.RGB24,false);
            try
            {
                camera.targetTexture=target;camera.aspect=(float)width/height;session.InterfaceView.SetViewport(width,height,target);
                var frame=(LuaTable)ExactSaveCodec.Decode(session.Authority.PresentationFrame(0)).Data;session.CameraRig.Overview(frame.Table("buildings"));session.InterfaceView.Refresh();
                for(int i=0;i<6;i++){camera.Render();Repaint();session.InterfaceView.FitLayout();}
                camera.Render();Repaint();RenderTexture.active=target;image.ReadPixels(new Rect(0,0,width,height),0,0);image.Apply();File.WriteAllBytes(path,image.EncodeToPNG());
            }
            finally{session.InterfaceView.SetViewport(width,height,null);camera.targetTexture=null;RenderTexture.active=previous;RenderTexture.ReleaseTemporary(target);UnityEngine.Object.DestroyImmediate(image);}
        }
        private sealed class MemoryFiles:ISaveFiles
        {
            private readonly System.Collections.Generic.Dictionary<string,string> values=new System.Collections.Generic.Dictionary<string,string>();
            public bool Exists(string name)=>values.ContainsKey(name);public string Read(string name)=>values[name];public void Write(string name,string value)=>values[name]=value;
        }
    }
}
