// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Reflection;
using MerchantKnights.Core;
using MerchantKnights.Runtime;
using UnityEditor;
using UnityEngine;
using UnityEngine.UIElements;

namespace MerchantKnights.Editor
{
    public static class CaptureOriginalFrontend
    {
        private sealed class Files:ISaveFiles
        {
            private readonly Dictionary<string,string> data=new Dictionary<string,string>();
            public bool Exists(string name)=>data.ContainsKey(name);public string Read(string name)=>data[name];public void Write(string name,string value)=>data[name]=value;
        }
        private static LuaTable Find(LuaTable node,string id)
        {
            if(node.Table("props").Get("id")as string==id)return node;
            foreach(LuaTable child in node.Table("children").Values){var found=Find(child,id);if(found!=null)return found;}return null;
        }
        private static void Repaint()
        {
            // Pinned Unity 2022.3 offscreen UI rendering; no desktop window or unlock is required.
            var type=typeof(VisualElement).Assembly.GetType("UnityEngine.UIElements.UIElementsRuntimeUtility");
            foreach(string name in new[]{"UpdateRuntimePanels","RepaintOffscreenPanels"})
            {
                var method=type.GetMethod(name,BindingFlags.Public|BindingFlags.NonPublic|BindingFlags.Static,null,Type.EmptyTypes,null);
                if(method==null)throw new MissingMethodException(type.FullName,name);method.Invoke(null,null);
            }
        }
        public static void Run()
        {
            PrepareOriginalUi.Run();
            string output=Path.GetFullPath(Path.Combine(Application.dataPath,"../../../Captures/Frontend"));Directory.CreateDirectory(output);
            Capture(1280,960,false,output+"/home-desktop.png");Capture(1280,960,true,output+"/new-game-desktop.png");Capture(390,844,true,output+"/new-game-mobile.png");
            Debug.Log("ORIGINAL_FRONTEND_CAPTURE_PASS "+output);
        }
        private static void Capture(int width,int height,bool newGame,string path)
        {
            var root=new GameObject("OriginalFrontendCapture");var panel=ScriptableObject.CreateInstance<PanelSettings>();
            var target=new RenderTexture(width,height,24,RenderTextureFormat.ARGB32,RenderTextureReadWrite.sRGB);target.Create();
            panel.targetTexture=target;panel.scaleMode=PanelScaleMode.ConstantPixelSize;
            var document=root.AddComponent<UIDocument>();document.panelSettings=panel;
            using var frontend=new LuaFrontend(Resources.Load<TextAsset>("LegacyAuthority.lua").text,Resources.Load<TextAsset>("LegacyFrontend.lua").text,new GenerationSaveStore(new Files()));
            var renderer=new OriginalWidgetTree(document.rootVisualElement,new OriginalUiAssets(),(_,__,___)=>{});
            var state=frontend.Start(width,height);if(newGame)state=frontend.Event(Find(state.Table("root"),"menu-new").Integer("uid"),"onClick");
            panel.scale=TownValues.Number(state.Get("scale"));renderer.Render(state.Table("root"));
            var previous=RenderTexture.active;var image=new Texture2D(width,height,TextureFormat.RGBA32,false);
            try
            {
                for(int i=0;i<6;i++){Repaint();state=frontend.Layout(renderer.Layout());renderer.Render(state.Table("root"));}
                Repaint();RenderTexture.active=target;image.ReadPixels(new Rect(0,0,width,height),0,0);image.Apply();File.WriteAllBytes(path,image.EncodeToPNG());
                Debug.Log("ORIGINAL_FRONTEND_CAPTURE "+width+"x"+height+" panel="+document.rootVisualElement.layout+" menu="+document.rootVisualElement.Q("menu-frame").layout);
            }
            finally{RenderTexture.active=previous;UnityEngine.Object.DestroyImmediate(image);UnityEngine.Object.DestroyImmediate(root);UnityEngine.Object.DestroyImmediate(panel);target.Release();UnityEngine.Object.DestroyImmediate(target);}
        }
    }
}
