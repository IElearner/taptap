// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using MerchantKnights.Runtime;
using Newtonsoft.Json;
using UnityEditor;
using UnityEngine;
using UnityEngine.Rendering;

namespace MerchantKnights.Editor
{
 // Matches legacy_reference_rt_capture.lua's controlled raw-UANI scene only.
 // No TownSession, Skinned postprocessing, furniture, tool or full-scene claim.
 public static class CaptureNativeControlledReference
 {
  const string ModelPath="tripo-cast-v1/utButcher/utButcher.mdl";
  const string ClipPath="production-motion-v3/candidates/husbandry-meat-v2/htButchers/portion_meat.ani";
  const string MaterialPath="tripo-cast-v1/utButcher/material.xml";
  public static void Run()
  {
   if(QualitySettings.activeColorSpace!=ColorSpace.Linear)throw new InvalidOperationException("Controlled native comparison requires the actual Linear project; it never changes PlayerSettings.");
   string output=Path.GetFullPath(Path.Combine(Application.dataPath,"../../.local-evidence/unity-native-controlled"));Directory.CreateDirectory(output);
   var root=new GameObject("NativeControlledReference");var oldRT=RenderTexture.active;var oldSun=RenderSettings.sun;var oldAmbient=RenderSettings.ambientLight;var oldMode=RenderSettings.ambientMode;bool oldFog=RenderSettings.fog,oldLinear=GraphicsSettings.lightsUseLinearIntensity;var oldSky=RenderSettings.skybox;var oldProbe=RenderSettings.defaultReflectionMode;float oldReflection=RenderSettings.reflectionIntensity;
   var enabled=new Dictionary<Light,bool>();foreach(var light in UnityEngine.Object.FindObjectsByType<Light>(FindObjectsInactive.Include,FindObjectsSortMode.None)){enabled[light]=light.enabled;light.enabled=false;}
   var oldIbl=Shader.GetGlobalFloat("_LegacySourceIblEnabled");var oldCube=Shader.GetGlobalTexture("_LegacySourceEnvCube");var oldRawAmbient=Shader.GetGlobalVector("_LegacySourceAmbient");var oldSinCos=Shader.GetGlobalVector("_LegacySourceEnvSinCos");float oldSpec=Shader.GetGlobalFloat("_LegacySourceSpecIntensity"),oldAO=Shader.GetGlobalFloat("_LegacySourceAmbientOcclusionIntensity"),oldRgbm=Shader.GetGlobalFloat("_LegacySourceRgbm");
   RenderTexture linear=null,final=null;Texture2D floats=null,image=null;
   try
   {
    GraphicsSettings.lightsUseLinearIntensity=true;RenderSettings.ambientMode=AmbientMode.Flat;RenderSettings.ambientLight=new Color(.25f,.25f,.25f,1).gamma;RenderSettings.fog=false;RenderSettings.skybox=null;RenderSettings.reflectionIntensity=0;RenderSettings.defaultReflectionMode=DefaultReflectionMode.Custom;
    var holder=new GameObject("NativeControlledCamera");holder.transform.SetParent(root.transform,false);var camera=holder.AddComponent<Camera>();camera.enabled=false;camera.renderingPath=RenderingPath.Forward;camera.orthographic=true;camera.orthographicSize=1.4f;camera.aspect=640f/480;camera.nearClipPlane=.1f;camera.farClipPlane=100;camera.allowHDR=true;camera.allowMSAA=false;camera.useOcclusionCulling=false;camera.cullingMask=1<<31;camera.clearFlags=CameraClearFlags.SolidColor;camera.transform.position=new Vector3(2.5f,1.8f,3.5f);camera.transform.LookAt(new Vector3(0,.9f,0));
    linear=new RenderTexture(8,8,24,RenderTextureFormat.ARGBFloat,RenderTextureReadWrite.Linear){antiAliasing=1,filterMode=FilterMode.Point};if(!linear.Create())throw new InvalidOperationException("Background contract probe RT allocation failed");floats=new Texture2D(8,8,TextureFormat.RGBAFloat,false,true);camera.targetTexture=linear;
    Color Clear(Color input){camera.backgroundColor=input;camera.Render();RenderTexture.active=linear;floats.ReadPixels(new Rect(0,0,8,8),0,0);floats.Apply(false);return floats.GetPixel(0,0);}
    var sourceClear=new Color(.18f,.18f,.18f,1);Color rawCase=Clear(sourceClear),gammaCase=Clear(sourceClear.gamma);
    float errorRaw=Mathf.Abs(rawCase.r-.18f)+Mathf.Abs(rawCase.g-.18f)+Mathf.Abs(rawCase.b-.18f),errorGamma=Mathf.Abs(gammaCase.r-.18f)+Mathf.Abs(gammaCase.g-.18f)+Mathf.Abs(gammaCase.b-.18f);
    if(Mathf.Min(errorRaw,errorGamma)>.0003f)throw new InvalidOperationException("Neither public Camera.backgroundColor input produced source raw-linear .18; inspect actual API instead of guessing its color contract.");
    bool backgroundNeedsGamma=errorGamma<errorRaw;camera.backgroundColor=backgroundNeedsGamma?sourceClear.gamma:sourceClear;
    var sunHolder=new GameObject("NativeControlledDirectional");sunHolder.transform.SetParent(root.transform,false);sunHolder.transform.rotation=Quaternion.LookRotation(new Vector3(.35f,-1,-.45f).normalized,Vector3.up);var sun=sunHolder.AddComponent<Light>();sun.type=LightType.Directional;sun.renderMode=LightRenderMode.ForcePixel;sun.color=Color.white.gamma;sun.intensity=1;sun.useColorTemperature=false;sun.shadows=LightShadows.None;sun.cullingMask=1<<31;RenderSettings.sun=sun;
    var cube=Resources.Load<Cubemap>("VisualEnvironment/DaySpecularHDR");if(!cube)throw new InvalidOperationException("Actual confirmed environment cube is required to bind the source ambient hook with spec=0.");LegacyVisualEnvironment.Apply(cube,false,new Vector3(.25f,.25f,.25f),0);
    var catalog=Resources.Load<TownAssetCatalog>("Town/catalog");if(!catalog)throw new InvalidOperationException("Missing actual Town/catalog");var asset=catalog.Model(ModelPath);var prefab=Resources.Load<GameObject>(asset.Resource);if(!prefab)throw new InvalidOperationException("Missing adopted Butcher prefab "+asset.Resource);var actor=UnityEngine.Object.Instantiate(prefab,root.transform);actor.transform.localPosition=Vector3.zero;actor.transform.localRotation=Quaternion.identity;actor.transform.localScale=Vector3.one;
    foreach(var node in actor.GetComponentsInChildren<Transform>(true))node.gameObject.layer=31;
    var imported=actor.GetComponent<UrhoImportedModel>();if(!imported)throw new InvalidOperationException("Actual original MDL import metadata missing");var animation=Resources.Load<UrhoAnimationAsset>(catalog.Animation(ClipPath));if(!animation)throw new InvalidOperationException("The exact original portion_meat UANI must load before sampling");var sampler=actor.AddComponent<UrhoPoseSampler>();sampler.Bind(imported);sampler.SetAnimation(animation);sampler.Sample(.58f);
    // Actor material XMLs are converted while each actor prefab is prepared;
    // TownAssetCatalog.Material intentionally contains procedural geometry only.
    // AssignMaterials retains original GeometryN_LOD geometry-to-XML binding.
    var converter=new UrhoXmlAssets(UrhoXmlAssets.TownRoot,PrepareTownCatalog.ResourcesRoot+"/Converted");converter.AssignMaterials(actor,new[]{MaterialPath},false);var material=converter.Material(MaterialPath);int skins=0,draws=0;
    foreach(var renderer in actor.GetComponentsInChildren<Renderer>(true))
    {
     renderer.shadowCastingMode=ShadowCastingMode.Off;renderer.receiveShadows=false;renderer.lightProbeUsage=LightProbeUsage.Off;renderer.reflectionProbeUsage=ReflectionProbeUsage.Off;draws++;
     if(renderer is SkinnedMeshRenderer skin){skin.forceMatrixRecalculationPerRender=true;skin.updateWhenOffscreen=true;skin.quality=SkinQuality.Bone4;skins++;}
    }
    if(skins==0)throw new InvalidOperationException("No actual original skinned mesh renderer was drawn");
    if(!material.shader.isSupported||ShaderUtil.ShaderHasError(material.shader))throw new InvalidOperationException("Original PBR shader failed actual platform compilation: "+material.shader.name);
    final=new RenderTexture(640,480,24,RenderTextureFormat.ARGB32,RenderTextureReadWrite.sRGB){antiAliasing=1,filterMode=FilterMode.Point};if(!final.Create())throw new InvalidOperationException("Controlled output RT allocation failed");image=new Texture2D(640,480,TextureFormat.RGBA32,false,true);camera.targetTexture=final;camera.Render();RenderTexture.active=final;image.ReadPixels(new Rect(0,0,640,480),0,0);image.Apply(false);File.WriteAllBytes(Path.Combine(output,"unity-native-controlled.png"),image.EncodeToPNG());
    var clear=image.GetPixel(0,0);int nonuniform=0;foreach(var p in image.GetPixels32())if(Mathf.Abs(p.r/255f-clear.r)+Mathf.Abs(p.g/255f-clear.g)+Mathf.Abs(p.b/255f-clear.b)>.01f)nonuniform++;
    float[] RGBA(Color c)=>new[]{c.r,c.g,c.b,c.a};
    var report=new{schema="unity-native-controlled-1",model=ModelPath,modelSHA256=imported.SourceSha256,animation=ClipPath,animationSHA256=animation.SourceSha256,sourceTime=.58,material=MaterialPath,shader=material.shader.name,skins,draws,nonuniformPixels=nonuniform,actualColorSpace=QualitySettings.activeColorSpace.ToString(),device=SystemInfo.graphicsDeviceType.ToString(),cameraPosition=new[]{2.5,1.8,3.5},lookAt=new[]{0,.9,0},fullOrtho=2.8,near=.1,far=100,sunDirection=new[]{.35,-1,-.45},ambientRaw=new[]{.25,.25,.25},specularEnvironmentIntensity=0,lightsUseLinearIntensity=GraphicsSettings.lightsUseLinearIntensity,backgroundSourceRaw=RGBA(sourceClear),backgroundProbeRawInput=RGBA(rawCase),backgroundProbeGammaInput=RGBA(gammaCase),backgroundSetterNeedsGamma=backgroundNeedsGamma,backgroundFinalStoredRGBA=RGBA(clear),nativeBackgroundStoredRGBA=new[]{117,117,117,255},presentation="Unity sRGB RT encoding; native GammaCorrection approximation is recorded as a comparison boundary",tonemap=false,bloom=false,iblSpecular=false,shadows=false,attachments=false,fullOriginalSceneValidated=false,actualRenderingPath=camera.actualRenderingPath.ToString(),targetSRGB=final.sRGB};File.WriteAllText(Path.Combine(output,"capture.json"),JsonConvert.SerializeObject(report,Formatting.Indented));if(nonuniform<16)throw new InvalidOperationException("Controlled output was uniform; actual original mesh was not visible");Debug.Log("UNITY_NATIVE_CONTROLLED_CAPTURE_COMPLETE "+output);
   }
   finally
   {
    RenderTexture.active=oldRT;RenderSettings.sun=oldSun;RenderSettings.ambientLight=oldAmbient;RenderSettings.ambientMode=oldMode;RenderSettings.fog=oldFog;RenderSettings.skybox=oldSky;RenderSettings.reflectionIntensity=oldReflection;RenderSettings.defaultReflectionMode=oldProbe;GraphicsSettings.lightsUseLinearIntensity=oldLinear;Shader.SetGlobalTexture("_LegacySourceEnvCube",oldCube);Shader.SetGlobalVector("_LegacySourceAmbient",oldRawAmbient);Shader.SetGlobalVector("_LegacySourceEnvSinCos",oldSinCos);Shader.SetGlobalFloat("_LegacySourceSpecIntensity",oldSpec);Shader.SetGlobalFloat("_LegacySourceAmbientOcclusionIntensity",oldAO);Shader.SetGlobalFloat("_LegacySourceRgbm",oldRgbm);Shader.SetGlobalFloat("_LegacySourceIblEnabled",oldIbl);foreach(var row in enabled)if(row.Key)row.Key.enabled=row.Value;UnityEngine.Object.DestroyImmediate(root);if(floats)UnityEngine.Object.DestroyImmediate(floats);if(image)UnityEngine.Object.DestroyImmediate(image);if(linear){linear.Release();UnityEngine.Object.DestroyImmediate(linear);}if(final){final.Release();UnityEngine.Object.DestroyImmediate(final);}
   }
  }
 }
}
