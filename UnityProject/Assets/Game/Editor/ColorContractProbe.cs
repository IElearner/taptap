// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using System.IO;
using Newtonsoft.Json;
using UnityEditor;
using UnityEngine;
using UnityEngine.Rendering;
namespace MerchantKnights.Editor
{
 // Root runs this exclusively, never in parallel with the game capture. This is
 // a raw shader-uniform probe, with no material lighting model or tone mapping.
 public static class ColorContractProbe
 {
  public static void Run()
  {
   var shader=Shader.Find("Hidden/MerchantKnights/ColorContractProbe");if(!shader||!shader.isSupported)throw new InvalidOperationException("Color contract probe shader unavailable");
   var root=new GameObject("ColorContractProbe");var oldRT=RenderTexture.active;var oldSun=RenderSettings.sun;var oldAmbient=RenderSettings.ambientLight;var oldMode=RenderSettings.ambientMode;var oldFogColor=RenderSettings.fogColor;var oldFogMode=RenderSettings.fogMode;float oldFogStart=RenderSettings.fogStartDistance,oldFogEnd=RenderSettings.fogEndDistance;bool oldFog=RenderSettings.fog,oldLinear=GraphicsSettings.lightsUseLinearIntensity;
   var lights=UnityEngine.Object.FindObjectsByType<Light>(FindObjectsInactive.Include,FindObjectsSortMode.None);var enabled=new Dictionary<Light,bool>();foreach(var light in lights){enabled[light]=light.enabled;light.enabled=false;}
   Material material=null;RenderTexture target=null;Texture2D read=null;
   try
   {
    // The camera MUST be a separate child. Moving a camera on root used to
    // move its subsequently parented quad to the same near-clipped position.
    var cameraHolder=new GameObject("ProbeCamera");cameraHolder.transform.SetParent(root.transform,false);var camera=cameraHolder.AddComponent<Camera>();camera.enabled=false;camera.orthographic=true;camera.orthographicSize=1;camera.nearClipPlane=.1f;camera.farClipPlane=10;camera.renderingPath=RenderingPath.Forward;camera.clearFlags=CameraClearFlags.SolidColor;camera.backgroundColor=new Color(.02f,.04f,.06f,0);camera.allowHDR=true;camera.allowMSAA=false;camera.useOcclusionCulling=false;camera.cullingMask=1<<31;camera.transform.localPosition=new Vector3(0,0,-2);
    target=new RenderTexture(8,8,24,RenderTextureFormat.ARGBFloat,RenderTextureReadWrite.Linear);target.filterMode=FilterMode.Point;target.antiAliasing=1;if(!target.Create())throw new InvalidOperationException("Floating-point probe target could not be created");camera.targetTexture=target;read=new Texture2D(8,8,TextureFormat.RGBAFloat,false,true);
    var quad=GameObject.CreatePrimitive(PrimitiveType.Quad);quad.transform.SetParent(root.transform,false);quad.layer=31;material=new Material(shader);quad.GetComponent<Renderer>().sharedMaterial=material;
    var holder=new GameObject("OnlyProbeLight");holder.transform.SetParent(root.transform,false);var sun=holder.AddComponent<Light>();sun.type=LightType.Directional;sun.renderMode=LightRenderMode.ForcePixel;sun.shadows=LightShadows.None;sun.cullingMask=1<<31;sun.useColorTemperature=false;RenderSettings.sun=sun;RenderSettings.fog=true;RenderSettings.fogMode=FogMode.Linear;RenderSettings.fogStartDistance=1;RenderSettings.fogEndDistance=3;RenderSettings.ambientMode=AmbientMode.Flat;
    var samples=new List<object>();
    Color Sample(int mode)
    {
     material.SetFloat("_ProbeMode",mode);camera.Render();RenderTexture.active=target;read.ReadPixels(new Rect(0,0,8,8),0,0);read.Apply(false);return read.GetPixel(4,4);
    }
    float[] RGBA(Color c)=>new[]{c.r,c.g,c.b,c.a};
    bool Near(float a,float b)=>Mathf.Abs(a-b)<.0001f;
    var control=Sample(0);var clear=read.GetPixel(0,0);bool drewControl=Near(control.r,.125f)&&Near(control.g,.375f)&&Near(control.b,.625f)&&Near(control.a,1)&&Near(clear.a,0);
    bool uniformFragmentsDrawn=true,lightPresent=true,ambientPresent=true,fogPresent=true;
    foreach(bool useLinear in new[]{false,true})foreach(float intensity in new[]{1f,2f})
    {
     GraphicsSettings.lightsUseLinearIntensity=useLinear;sun.color=new Color(.5f,.25f,.75f);sun.intensity=intensity;RenderSettings.ambientLight=new Color(.5f,.25f,.75f);RenderSettings.fogColor=new Color(.5f,.25f,.75f);
     Color direct=Sample(1),ambient=Sample(2),ambientModel=Sample(3),fog=Sample(4),sh=Sample(5);
     uniformFragmentsDrawn&=Near(direct.a,1)&&Near(ambient.a,1)&&Near(ambientModel.a,1)&&Near(fog.a,1)&&Near(sh.a,1);
     // Presence tests use RGB explicitly; alpha=1 is only a draw proof.
     lightPresent&=Mathf.Max(direct.r,Mathf.Max(direct.g,direct.b))>0;ambientPresent&=Mathf.Max(ambient.r,Mathf.Max(ambientModel.r,sh.r))>0;fogPresent&=Mathf.Max(fog.r,Mathf.Max(fog.g,fog.b))>0;
     samples.Add(new{useLinear,intensity,setRGB=new[]{.5,.25,.75},lightPublic=RGBA(sun.color),ambientPublic=RGBA(RenderSettings.ambientLight),fogPublic=RGBA(RenderSettings.fogColor),shaderLight=RGBA(direct),shaderAmbientSky=RGBA(ambient),shaderLightModelAmbient=RGBA(ambientModel),shaderFog=RGBA(fog),shaderSHUp=RGBA(sh)});
    }
    bool valid=drewControl&&uniformFragmentsDrawn&&lightPresent&&ambientPresent&&fogPresent;
    var report=new{schema="unity-color-input-contract-2",valid,activeColorSpace=QualitySettings.activeColorSpace.ToString(),device=SystemInfo.graphicsDeviceType.ToString(),renderPipeline=GraphicsSettings.currentRenderPipeline?GraphicsSettings.currentRenderPipeline.name:"builtin",requestedRenderingPath=camera.renderingPath.ToString(),actualRenderingPath=camera.actualRenderingPath.ToString(),lightRenderMode=sun.renderMode.ToString(),cameraPosition=RGBA(new Color(camera.transform.position.x,camera.transform.position.y,camera.transform.position.z)),quadPosition=RGBA(new Color(quad.transform.position.x,quad.transform.position.y,quad.transform.position.z)),targetFormat=target.graphicsFormat.ToString(),targetSRGB=target.sRGB,rawShaderNoTonemap=true,controlRGBA=RGBA(control),clearRGBA=RGBA(clear),drewControl,uniformFragmentsDrawn,lightPresent,ambientPresent,fogPresent,samples};Directory.CreateDirectory("../Reports");File.WriteAllText("../Reports/unity-color-contract-v2.json",JsonConvert.SerializeObject(report,Formatting.Indented));if(!valid)throw new InvalidOperationException("Color probe validity control failed; inspect ../Reports/unity-color-contract-v2.json before interpreting any RGB");Debug.Log("COLOR_CONTRACT_PROBE_COMPLETE ../Reports/unity-color-contract-v2.json");
   }
   finally
   {
    RenderTexture.active=oldRT;RenderSettings.sun=oldSun;RenderSettings.ambientLight=oldAmbient;RenderSettings.ambientMode=oldMode;RenderSettings.fog=oldFog;RenderSettings.fogColor=oldFogColor;RenderSettings.fogMode=oldFogMode;RenderSettings.fogStartDistance=oldFogStart;RenderSettings.fogEndDistance=oldFogEnd;GraphicsSettings.lightsUseLinearIntensity=oldLinear;
    foreach(var entry in enabled)if(entry.Key)entry.Key.enabled=entry.Value;UnityEngine.Object.DestroyImmediate(root);if(material)UnityEngine.Object.DestroyImmediate(material);if(read)UnityEngine.Object.DestroyImmediate(read);if(target){target.Release();UnityEngine.Object.DestroyImmediate(target);}
   }
  }
 }
}
