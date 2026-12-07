// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Reflection;
using UnityEngine;
using UnityEngine.UIElements;
namespace MerchantKnights.Runtime
{
    // Explicit engine rendering for locked/headless acceptance recording. The
    // original scene quality target and native-pixel HUD keep their own sizes.
    public static class TownOffscreenCapture
    {
        private static readonly Type Utility=typeof(VisualElement).Assembly.GetType("UnityEngine.UIElements.UIElementsRuntimeUtility",true);
        private static readonly MethodInfo UpdatePanels=Method("UpdateRuntimePanels"),RepaintPanels=Method("RepaintOffscreenPanels");
        private static MethodInfo Method(string name)=>Utility.GetMethod(name,BindingFlags.Public|BindingFlags.NonPublic|BindingFlags.Static,null,Type.EmptyTypes,null)??throw new MissingMethodException(Utility.FullName,name);
        public static void Render(TownSession session,RenderTexture destination)
        {
            var camera=session.CameraRig.Camera;session.DistantView.DrawForCamera(camera);
            if(session.CameraRig.SceneSurface&&session.CameraRig.SceneSurface.Active)
            {
                camera.Render();bool previous=GL.sRGBWrite;
                try{GL.sRGBWrite=QualitySettings.activeColorSpace==ColorSpace.Linear;Graphics.Blit(camera.targetTexture,destination);}finally{GL.sRGBWrite=previous;}
            }
            else
            {
                var previous=camera.targetTexture;
                try{camera.targetTexture=destination;camera.Render();}finally{camera.targetTexture=previous;}
            }
            UpdatePanels.Invoke(null,null);RepaintPanels.Invoke(null,null);
        }
    }
}
