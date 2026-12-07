// SPDX-License-Identifier: AGPL-3.0-only
using System;
using MerchantKnights.Core;
using MerchantKnights.Runtime;
using NUnit.Framework;
using UnityEngine;
namespace MerchantKnights.Tests
{
 public sealed class OriginalPoseTransitionTests
 {
  private static LuaTable Layer(string file,double weight)=>new LuaTable{["file"]=file,["time"]=0d,["weight"]=weight,["excluded"]=new LuaTable()};
  private static UrhoAnimationAsset Constant(float x)
  {
   // Transient numeric fixture only. No adopted animation or product asset is added.
   var clip=ScriptableObject.CreateInstance<UrhoAnimationAsset>();clip.Duration=1;clip.Tracks=new[]{new UrhoAnimationKeys{BoneName="Joint",Channels=1,Columns=4,Keys=new[]{0f,x,0f,0f}}};return clip;
  }
  [Test]public void FirstPartialStateBlendsBindPoseAndEqualLayerStatesRemainSequential()
  {
   var root=new GameObject("OriginalControllerBlendProbe");var a=Constant(6);var b=Constant(10);
   try
   {
    var joint=new GameObject("Joint").transform;joint.SetParent(root.transform,false);joint.localPosition=new Vector3(2,0,0);
    var model=root.AddComponent<UrhoImportedModel>();model.Bones=new[]{joint};var sampler=root.AddComponent<UrhoPoseSampler>();sampler.Bind(model);
    var layers=new LuaTable{[1L]=Layer("A",.5),[2L]=Layer("B",.5)};
    OriginalPoseTransition.Sample(sampler,layers,file=>file=="A"?a:b);
    Assert.That(joint.localPosition.x,Is.EqualTo(7).Within(.00001),"Original bind*.25+A*.25+B*.5; neither normalized A/B crossfade nor first-state full weight.");
    ((LuaTable)layers[1L]).Table("excluded")["Joint"]=true;
    OriginalPoseTransition.Sample(sampler,layers,file=>file=="A"?a:b);Assert.That(joint.localPosition.x,Is.EqualTo(6).Within(.00001),"Old state's bone mask must remain in force.");
    OriginalPoseTransition.Sample(sampler,new LuaTable(),file=>a);Assert.That(joint.localPosition.x,Is.EqualTo(2).Within(.00001),"StopAll resets to the original bind pose.");
   }
   finally{UnityEngine.Object.DestroyImmediate(a);UnityEngine.Object.DestroyImmediate(b);UnityEngine.Object.DestroyImmediate(root);}
  }
  [Test]public void SourceControllerKeepsOldTimeAndMaskWhilePausedFadeUsesEngineFrameOnly()
  {
   using var vm=new NativeLuaState();var authority=Resources.Load<TextAsset>("LegacyAuthority.lua");var tracker=Resources.Load<TextAsset>("LegacyPoseTransitions.lua");Assert.That(tracker,Is.Not.Null);vm.Execute(authority.text);
   vm.Execute("__transition=(function()\n"+tracker.text+"\nend)();__transition.Configure({Reference=function(_,name)return{name=name,length=2}end});__a={layers={},visible=true};__c={};__a.controller=__c;function __c:PlayExclusive(file,layer)__a.layers[layer]={file=file,excluded={}};return true end;function __c:SetSpeed()end;function __c:SetTime()end;function __c:Stop()end;function __c:StopAll()__a.layers={}end;__transition.Wrap(__a);__c:PlayExclusive('seat',0,true,0);__c:SetSpeed('seat',0);__c:SetTime('seat',.8);__a.layers[0].excluded.Hand=true;__transition.Update(__a,0,0);__c:PlayExclusive('food',0,true,.12);__c:SetSpeed('food',0);__c:SetTime('food',.2);__transition.Update(__a,.06,1);return ''");
   var first=(LuaTable)ExactSaveCodec.Decode(vm.Execute("return require('platform.Codec').Encode(__transition.Layers(__a),1)")).Data;
   Assert.That(TownValues.Number(((LuaTable)first[1L]).Get("weight")),Is.EqualTo(.5f).Within(.000001));Assert.That(TownValues.Number(((LuaTable)first[1L]).Get("time")),Is.EqualTo(.8f).Within(.000001));Assert.That(((LuaTable)first[1L]).Table("excluded").Get("Hand"),Is.True);
   string initial=vm.Execute("return require('platform.Codec').Encode(__transition.Layers(__a),1)");
   Assert.That(vm.Execute("__transition.Update(__a,.06,1);return require('platform.Codec').Encode(__transition.Layers(__a),1)"),Is.EqualTo(initial),"Extra render cannot advance a fade twice.");
   var settled=(LuaTable)ExactSaveCodec.Decode(vm.Execute("__transition.Update(__a,.06,2);return require('platform.Codec').Encode(__transition.Layers(__a),1)")).Data;
   Assert.That(settled.Count,Is.EqualTo(1));Assert.That(((LuaTable)settled[1L]).Get("file"),Is.EqualTo("food"));Assert.That(TownValues.Number(((LuaTable)settled[1L]).Get("time")),Is.EqualTo(.2f).Within(.000001),"Engine fade does not advance source animation time.");
  }
 }
}
