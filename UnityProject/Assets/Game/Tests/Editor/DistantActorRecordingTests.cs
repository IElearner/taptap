// SPDX-License-Identifier: AGPL-3.0-only
using MerchantKnights.Core;
using MerchantKnights.Runtime;
using NUnit.Framework;
using UnityEngine.TestTools;
using UnityEngine;
namespace MerchantKnights.Tests
{
 public sealed class DistantActorRecordingTests
 {
  private static string Source(string path){var text=Resources.Load<TextAsset>(path);Assert.That(text,Is.Not.Null,"Missing staged original distant resource "+path);return text.text;}
  private static string Quote(string text){string eq="======";while(text.Contains("]"+eq+"]"))eq+="=";return "["+eq+"["+text+"]"+eq+"]";}
  [Test]public void OriginalCarryWaitsForCompleteStaticPoseAndRendersWithoutSkeletons()
  {
   using var vm=new NativeLuaState();vm.Execute(Source("LegacyAuthority.lua"));vm.Execute("(function()\n"+Source("LegacySpatial.lua")+"\nend)();return ''");
   vm.Execute("SDK=(function()\n"+Source("LegacyProductionObjects.lua")+"\nend)();SDK.Configure(cjson.decode("+Quote(Source("LegacyProductionObjectsData"))+"));D=(function()\n"+Source("LegacyDistantActors.lua")+"\nend)();D.Configure(SDK,cjson.decode("+Quote(Source("LegacyDistantActorsData"))+"),{readyResources={}});return ''");
   string result=vm.Execute(@"s={world={},time=0};u={id=1,type='utSerf'};d=require('scheme1.SkinnedActors').Definition('utSerf');p={visible=true,inView=true,position={0,0,0},direction='S',mode='walk',time=0,distance=0,walkPhase=.3,carry='wtTimber'}
for i=1,4 do D.Begin(s);assert(not D.Actor(u,p,d,true).ready);D.Frame()end;assert(#D.ResourceRequests()>0)
for i=1,8 do local ready={};for _,request in ipairs(D.ResourceRequests())do ready[#ready+1]=request.key end;D.ResourcesReady(ready);D.Begin(s);D.Actor(u,p,d,true);D.Frame()end
local frame=D.Frame();assert(frame.actors[1].ready);assert(D.State().distantProps[1].cargo);return require('platform.Codec').Encode(frame,1)");
   var frame=(LuaTable)ExactSaveCodec.Decode(result).Data;var root=new GameObject("OriginalDistantTest");var cameraRoot=new GameObject("OriginalDistantCamera");var lightRoot=new GameObject("OriginalDistantLight");var target=new RenderTexture(128,128,24);Texture2D pixels=null;
   try
   {
    var catalog=Resources.Load<TownDistantActorCatalog>("DistantActors/catalog");Assert.That(catalog,Is.Not.Null);
    root.layer=31;var view=root.AddComponent<TownDistantActorView>();view.Bind(catalog,new TownAssetStore());view.Apply(frame);
    Assert.That(view.InstanceCount,Is.EqualTo(2));Assert.That(view.GroupCount,Is.EqualTo(2));Assert.That(root.GetComponentsInChildren<SkinnedMeshRenderer>(true),Is.Empty);
    foreach(var row in catalog.Materials)Assert.That(Resources.Load<Material>(row.Resource).enableInstancing,Is.True,"Original asset must retain the instancing build variant: "+row.LegacyPath);
    var camera=cameraRoot.AddComponent<Camera>();camera.cullingMask=1<<31;camera.orthographic=true;camera.orthographicSize=1.5f;camera.nearClipPlane=.01f;camera.farClipPlane=20;camera.clearFlags=CameraClearFlags.SolidColor;camera.backgroundColor=new Color(.13f,.17f,.23f,1);camera.transform.position=new Vector3(0,1,-5);camera.transform.LookAt(new Vector3(0,1,0));camera.targetTexture=target;
    var light=lightRoot.AddComponent<Light>();light.cullingMask=1<<31;light.type=LightType.Directional;light.intensity=1.2f;light.transform.rotation=Quaternion.Euler(45,-30,0);
    view.DrawForCamera(camera);Assert.That(view.DrawCallsLastCamera,Is.GreaterThanOrEqualTo(2));camera.Render();
    var previous=RenderTexture.active;try{RenderTexture.active=target;pixels=new Texture2D(128,128,TextureFormat.RGBA32,false);pixels.ReadPixels(new Rect(0,0,128,128),0,0);pixels.Apply();}finally{RenderTexture.active=previous;}
    var image=pixels.GetPixels32();var corner=image[0];int visible=0;foreach(var pixel in image)if(System.Math.Abs(pixel.r-corner.r)+System.Math.Abs(pixel.g-corner.g)+System.Math.Abs(pixel.b-corner.b)>12)visible++;
    Assert.That(visible,Is.GreaterThan(12),"Actual Camera.Render must draw the original static person and cargo, not only create graph counts");LogAssert.NoUnexpectedReceived();
    var empty=(LuaTable)ExactSaveCodec.Decode(vm.Execute("D.Begin(s);D.Actor(u,p,d,false);return require('platform.Codec').Encode(D.Frame(),1)")).Data;view.Apply(empty);Assert.That(view.InstanceCount,Is.Zero);
   }
   finally{Object.DestroyImmediate(root);Object.DestroyImmediate(cameraRoot);Object.DestroyImmediate(lightRoot);if(pixels)Object.DestroyImmediate(pixels);target.Release();Object.DestroyImmediate(target);}
  }
 }
}
