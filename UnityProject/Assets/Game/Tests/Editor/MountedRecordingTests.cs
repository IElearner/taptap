// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using System.Linq;
using MerchantKnights.Core;
using MerchantKnights.Runtime;
using NUnit.Framework;
using UnityEngine;
namespace MerchantKnights.Tests
{
 public sealed class MountedRecordingTests
 {
  private static string Quote(string s){string eq="=";while(s.Contains("]"+eq+"]"))eq+="=";return "["+eq+"[\n"+s+"]"+eq+"]";}
  private static string Source(string path){var a=Resources.Load<TextAsset>(path);Assert.That(a,Is.Not.Null,"Missing mounted source resource "+path);return a.text;}
  private static LuaTable Frame(NativeLuaState vm,string code)=>(LuaTable)ExactSaveCodec.Decode(vm.Execute(code+";return require('platform.Codec').Encode(__mount.Frame(),1)")).Data;
  [TestCase("utScout")][TestCase("utKnight")][TestCase("utVagabond")]
  public void IsolatedOriginalMountedGaitSamplesRealGenericBonesAndStops(string role)
  {
   // The 300-person review has no cavalry. These are explicitly isolated source definitions.
   using var vm=new NativeLuaState();vm.Execute(Source("LegacyAuthority.lua"));
   vm.Execute("(function()\n"+Source("LegacySpatial.lua")+"\nend)();__sdk=(function()\n"+Source("LegacyProductionObjects.lua")+"\nend)();__sdk.Configure(cjson.decode("+Quote(Source("LegacyProductionObjectsData"))+"));__mount=(function()\n"+Source("LegacyMounted.lua")+"\nend)();__mount.Configure(__sdk);__d=assert(require('scheme1.SkinnedActors').Definition('"+role+"'));function __step(z,mode)__mount.BeginFrame();local p={position={0,0,z},mode=mode,visible=true,direction='S',time=1};__mount.AttachPose(1,p);__offset=__mount.UpdateActor(1,__d,p,true,true)end;return ''");
   var root=new GameObject("IsolatedOriginalMountedTest");var anchor=new GameObject("ActorCommonRoot");
   try
   {
    anchor.transform.SetParent(root.transform,false);anchor.transform.position=new Vector3(7,0,9);
    var view=root.AddComponent<TownMountedView>();view.Bind(Resources.Load<TownProductionObjectCatalog>("ProductionObjects/catalog"),Resources.Load<TownMountedCatalog>("Mounted/catalog"),new TownAssetStore());
    var first=Frame(vm,"__step(0,'walk')");view.Apply(first,id=>anchor.transform);
    var models=anchor.GetComponentsInChildren<UrhoImportedModel>(true);Assert.That(models.Length,Is.GreaterThan(0));Assert.That(anchor.GetComponentsInChildren<SkinnedMeshRenderer>(true).Length,Is.GreaterThan(0));
    var bones=models.SelectMany(m=>m.Bones).ToArray();var before=bones.Select(b=>b.localRotation).ToArray();
    foreach(var model in models)model.GetComponent<UrhoPoseSampler>().ResetBindPose();var bind=bones.Select(b=>b.localRotation).ToArray();view.Apply(first,id=>anchor.transform);
    var moved=Frame(vm,"__step(.1,'walk')");view.Apply(moved,id=>anchor.transform);
    Assert.That(bones.Where((b,i)=>Quaternion.Angle(b.localRotation,before[i])>.01f).Any(),Is.True,"Source stride phase must deform the imported Generic skeleton.");
    var mount=(LuaTable)first.Table("mounts")["1"];var offset=TownValues.Vector(mount.Table("riderRootOffsetNative"));
    Assert.That(offset,Is.Not.EqualTo(Vector3.zero));Assert.That(anchor.transform.position,Is.EqualTo(new Vector3(7,0,9)),"Rider offset must not move the horse/common actor anchor.");
    view.Apply(Frame(vm,"__step(.1,'idle')"),id=>anchor.transform);
    for(int i=0;i<bones.Length;i++)Assert.That(Quaternion.Angle(bones[i].localRotation,bind[i]),Is.LessThan(.001f),"StopAll must restore original bind pose.");
    view.Apply(Frame(vm,"__mount.BeginFrame()"),id=>anchor.transform);Assert.That(anchor.GetComponentsInChildren<UrhoImportedModel>(true).Length,Is.EqualTo(0));
   }
   finally{UnityEngine.Object.DestroyImmediate(root);}
  }
 }
}
