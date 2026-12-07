// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.IO;
using MerchantKnights.Runtime;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.Rendering;

namespace MerchantKnights.Editor
{
    // Internal calibration captures only. This is deliberately not a game scene.
    public static class CaptureVisualCalibration
    {
        public static void Run()
        {
            UrhoXmlAssets.PrepareCalibration();
            var previousSpace=PlayerSettings.colorSpace;
            try
            {
                PlayerSettings.colorSpace=ColorSpace.Linear;
                EditorSceneManager.NewScene(NewSceneSetup.EmptyScene,NewSceneMode.Single);
                RenderSettings.ambientMode=AmbientMode.Flat; RenderSettings.ambientLight=new Color(.25f,.25f,.25f); RenderSettings.ambientIntensity=1;
                RenderSettings.fog=false; RenderSettings.reflectionIntensity=0;
                var light=new GameObject("CalibrationLight").AddComponent<Light>();
                light.type=LightType.Directional;light.color=Color.white;light.intensity=1;light.shadows=LightShadows.None;
                light.transform.rotation=Quaternion.LookRotation(new Vector3(.35f,-1,-.45f));
                var camera=new GameObject("CalibrationCamera").AddComponent<Camera>();
                camera.orthographic=true;camera.nearClipPlane=.1f;camera.farClipPlane=100;camera.clearFlags=CameraClearFlags.SolidColor;
                camera.backgroundColor=new Color(.18f,.18f,.18f);camera.allowHDR=false;camera.allowMSAA=false;
                string output=Path.GetFullPath(Path.Combine(Application.dataPath,"../../../Captures/Calibration"));Directory.CreateDirectory(output);
                var converter=new UrhoXmlAssets(UrhoXmlAssets.CalibrationRoot,UrhoXmlAssets.CalibrationOutput);
                var mill=UnityEngine.Object.Instantiate(AssetDatabase.LoadAssetAtPath<GameObject>(UrhoXmlAssets.CalibrationOutput+"/building-roofs-v1/finished/htMill/Prefab/Asset.prefab"));
                Capture(camera,new Vector3(-3.38f,4,1.59735f),new Vector3(15,10,18),18,output+"/unity-mill-front.png");
                Capture(camera,new Vector3(-3.38f,4,1.59735f),new Vector3(-15,10,-18),18,output+"/unity-mill-back.png");
                UnityEngine.Object.DestroyImmediate(mill);
                var actor=UnityEngine.Object.Instantiate(AssetDatabase.LoadAssetAtPath<GameObject>(UrhoXmlAssets.CalibrationRoot+"/tripo-cast-v1/utBaker/utBaker.mdl"));
                converter.AssignMaterials(actor,new[]{"tripo-cast-v1/utBaker/material.xml"});
                var sampler=actor.AddComponent<UrhoPoseSampler>();sampler.Bind(actor.GetComponent<UrhoImportedModel>());
                var clip=AssetDatabase.LoadAssetAtPath<UrhoAnimationAsset>(UrhoXmlAssets.CalibrationRoot+"/production-motion-v3/htBakery/fold_dough.ani");sampler.SetAnimation(clip);
                for(int phase=0;phase<3;phase++)
                {
                    sampler.Sample(clip.Duration*phase/2);
                    Capture(camera,new Vector3(0,.8f,0),new Vector3(2,.6f,3),2.2f,output+"/unity-baker-"+phase+".png");
                }
                UnityEngine.Object.DestroyImmediate(actor);
                File.WriteAllText(output+"/unity-capture-settings.json","{\"purpose\":\"internal conversion calibration, not gameplay acceptance\",\"width\":1280,\"height\":960,\"colorSpace\":\"Linear\",\"ambient\":[0.25,0.25,0.25],\"direction\":[0.35,-1,-0.45],\"shadows\":false,\"visualParity\":\"pending\"}\n");
                Debug.Log("VISUAL_CALIBRATION_CAPTURE_PASS "+output);
            }
            finally { PlayerSettings.colorSpace=previousSpace; }
        }
        private static void Capture(Camera camera,Vector3 center,Vector3 offset,float height,string file)
        {
            camera.transform.position=center+offset;camera.transform.rotation=Quaternion.LookRotation(-offset);camera.orthographicSize=height/2;camera.aspect=1280f/960;
            var target=RenderTexture.GetTemporary(1280,960,24,RenderTextureFormat.ARGB32,RenderTextureReadWrite.sRGB);
            var previous=RenderTexture.active;var image=new Texture2D(1280,960,TextureFormat.RGB24,false);
            try
            {
                camera.targetTexture=target;camera.Render();RenderTexture.active=target;
                image.ReadPixels(new Rect(0,0,1280,960),0,0);image.Apply();File.WriteAllBytes(file,image.EncodeToPNG());
            }
            finally { camera.targetTexture=null;RenderTexture.active=previous;RenderTexture.ReleaseTemporary(target);UnityEngine.Object.DestroyImmediate(image); }
        }
    }
}
