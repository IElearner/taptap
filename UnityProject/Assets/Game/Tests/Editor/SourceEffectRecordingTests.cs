// SPDX-License-Identifier: AGPL-3.0-only
using System.Linq;
using MerchantKnights.Core;
using MerchantKnights.Runtime;
using NUnit.Framework;
using UnityEngine;
namespace MerchantKnights.Tests
{
 public sealed class SourceEffectRecordingTests
 {
  private static string Quote(string s){string eq="=";while(s.Contains("]"+eq+"]"))eq+="=";return "["+eq+"[\n"+s+"]"+eq+"]";}
  private static string Source(string path){var value=Resources.Load<TextAsset>(path);Assert.That(value,Is.Not.Null,path);return value.text;}
  [Test]public void OriginalV3WoodImpactExportsSixActualActorLocalChipMeshesAndHidesOutsideView()
  {
   using var vm=new NativeLuaState();vm.Execute(Source("LegacyAuthority.lua"));
   vm.Execute("(function()\n"+Source("LegacySpatial.lua")+"\nend)();__sdk=(function()\n"+Source("LegacyProductionObjects.lua")+"\nend)();__sdk.Configure(cjson.decode("+Quote(Source("LegacyProductionObjectsData"))+"));__fx=(function()\n"+Source("LegacySourceEffects.lua")+"\nend)();__fx.Configure(__sdk,cjson.decode("+Quote(Source("LegacySourceEffectsData"))+"));local n=require('scheme1.NativeSession').New{mode='peace',difficulty='normal',seed=17};local d=assert(require('scheme1.SkinnedActors').Definition('utWoodcutter','htWoodcutters'));local c=d.clips.fell_tree;assert(c.file:find('woodcutter-chop-v3',1,true));__actor={role='utWoodcutter',definition=d,clip='fell_tree',clipTime=(c.contact or c.duration*.65)+.04,visible=true,objectAttachmentNodes={}};__s={world=n.view,time=1,span=14,focusX=0,focusZ=0,options={quality='high'},poses={[1]={mode='work',visible=true,inView=true,actorPixels=80,position={0,0,0},contact={.4,1,.8},outdoorPlan={action='chop'},workElapsed=.04}},buildings={}};__frames={['1']={root={position={0,0,0},rotationXYZW={0,0,0,1},scale={1,1,1}},attachments={},bones={}}};return ''");
   LuaTable Frame()=>(LuaTable)ExactSaveCodec.Decode(vm.Execute("return require('platform.Codec').Encode(__fx.AfterBones(__s,{[1]=__actor},__frames,.4),1)")).Data;
   var frame=Frame();Assert.That(TownValues.Number(frame.Table("woodImpact").Get("active")),Is.EqualTo(6));
   var root=new GameObject("IsolatedOriginalWoodImpact");
   try
   {
    var view=root.AddComponent<TownSourceEffects>();view.Bind(Resources.Load<TownProductionObjectCatalog>("SourceEffects/catalog"),new TownAssetStore());view.Apply(frame);
    Assert.That(root.GetComponentsInChildren<MeshRenderer>(false).Count(x=>x.transform.lossyScale.sqrMagnitude>0),Is.EqualTo(6),"The original crop/production pools use zero scale; six nondegenerate actor-local chips must reach the runtime renderer.");
    vm.Execute("__s.poses[1].inView=false;return ''");view.Apply(Frame());
    Assert.That(root.GetComponentsInChildren<MeshRenderer>(false).Count(x=>x.transform.lossyScale.sqrMagnitude>0),Is.EqualTo(0),"Original inView guard must hide all six fragments.");
   }
   finally{UnityEngine.Object.DestroyImmediate(root);}
  }
  [Test]public void OriginalPaidSparkContactProducesVisibleOriginalFragmentMeshes()
  {
   using var vm=new NativeLuaState();vm.Execute(Source("LegacyAuthority.lua"));
   vm.Execute("(function()\n"+Source("LegacySpatial.lua")+"\nend)();__sdk=(function()\n"+Source("LegacyProductionObjects.lua")+"\nend)();__sdk.Configure(cjson.decode("+Quote(Source("LegacyProductionObjectsData"))+"));__fx=(function()\n"+Source("LegacySourceEffects.lua")+"\nend)();__fx.Configure(__sdk,cjson.decode("+Quote(Source("LegacySourceEffectsData"))+"));local n=require('scheme1.NativeSession').New{mode='peace',difficulty='normal',seed=17};__s={world=setmetatable({paused=false},{__index=n.view}),time=1,focusX=0,focusZ=0,span=14,options={quality='high'},poses={},lastDetailActors={[1]=true},buildings={}};local d=assert(require('scheme1.SkinnedActors').Definition('utSmith','htArmorSmithy'));__event=d.productionBank.effects[1];__duration=d.productionBank.clips[__event.clip].duration;__actor={definition=d,clip=__event.clip,clipTime=(__event.phase-.01)*__duration,file=d.productionBank.clips[__event.clip].file,visible=true,mode='work',objectAttachmentNodes={tool1=__sdk.CreateProp(__event.prop)}};__s.poses[1]={mode='work',visible=true,inView=true,actorPixels=100,position={0,0,0}};local e=__event;local p={};for i=1,3 do p[i]=e.expectedActor[i]-e.tip[i]end;__frames={['1']={root={position={0,0,0},rotationXYZW={0,0,0,1},scale={1,1,1}},attachments={tool1={position=p,rotationXYZW={0,0,0,1},scale={1,1,1},prop=e.prop,socket=e.socket}},bones={}}};__fx.AfterBones(__s,{[1]=__actor},__frames,.4);__s.time=1.02;__actor.clipTime=(__event.phase+.005)*__duration;return ''");
   var frame=(LuaTable)ExactSaveCodec.Decode(vm.Execute("return require('platform.Codec').Encode(__fx.AfterBones(__s,{[1]=__actor},__frames,.4),1)")).Data;
   Assert.That(TownValues.Number(frame.Table("production").Get("active")),Is.EqualTo(3));
   var root=new GameObject("IsolatedOriginalSourceEffects");
   try
   {
    var view=root.AddComponent<TownSourceEffects>();view.Bind(Resources.Load<TownProductionObjectCatalog>("SourceEffects/catalog"),new TownAssetStore());view.Apply(frame);
    int visible=0;foreach(var renderer in root.GetComponentsInChildren<MeshRenderer>(false))if(renderer.transform.lossyScale.sqrMagnitude>0)visible++;
    Assert.That(visible,Is.GreaterThanOrEqualTo(3),"The original emitter must produce actual original fragment model draws.");
   }
   finally{UnityEngine.Object.DestroyImmediate(root);}
  }
 }
}
