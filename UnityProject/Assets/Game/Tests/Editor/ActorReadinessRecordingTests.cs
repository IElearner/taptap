// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections;
using System.Collections.Generic;
using System.Reflection;
using MerchantKnights.Core;
using MerchantKnights.Runtime;
using NUnit.Framework;
using UnityEngine;
using UnityEngine.TestTools;
namespace MerchantKnights.Tests
{
 public sealed class ActorReadinessRecordingTests
 {
  private static string Source(string name){var text=Resources.Load<TextAsset>(name);Assert.That(text,Is.Not.Null,"Missing original readiness input "+name);return text.text;}
  private static string Quote(string text){string eq="======";while(text.Contains("]"+eq+"]"))eq+="=";return "["+eq+"["+text+"]"+eq+"]";}
  private static string Find(TownResource[] rows,string path){foreach(var row in rows??Array.Empty<TownResource>())if(row.LegacyPath==path)return row.Resource;return null;}
  [UnityTest]public IEnumerator TimedOutResourceCanBeJoinedAgainWithoutStartingAnotherLoad()
  {
   const string path="LegacyActorReadinessData";
   double seconds=10;
   const BindingFlags flags=BindingFlags.Instance|BindingFlags.NonPublic;
   var constructor=typeof(TownAssetStore).GetConstructor(flags,null,new[]{typeof(Func<double>)},null);
   var store=(TownAssetStore)constructor.Invoke(new object[]{(Func<double>)(()=>seconds)});
   var pending=(Dictionary<string,ResourceRequest>)typeof(TownAssetStore).GetField("pending",flags).GetValue(store);
   var waiting=store.LoadAsync<TextAsset>(path);
   Assert.That(waiting.MoveNext(),Is.True);
   Assert.That(waiting.Current,Is.Null);
   ResourceRequest request=pending[path];
   seconds=70;
   Assert.Throws<TimeoutException>(()=>waiting.MoveNext());
   Assert.That(store.Get<TextAsset>(path),Is.Null);
   Assert.That(pending[path],Is.SameAs(request));
   var retry=store.LoadAsync<TextAsset>(path);
   Assert.That(retry.MoveNext(),Is.True);
   Assert.That(pending[path],Is.SameAs(request));
   yield return AwaitActual(retry);
   Assert.That(store.Get<TextAsset>(path),Is.Not.Null);
   Assert.That(pending.ContainsKey(path),Is.False);
  }
  // EditMode supports null frame yields, rather than yielding a ResourceRequest
  // directly. Drive the production coroutine and wait on the real operation.
  private static IEnumerator AwaitActual(IEnumerator operation)
  {
   while(operation.MoveNext())
   {
    if(operation.Current is AsyncOperation request){while(!request.isDone)yield return null;}
    else if(operation.Current is IEnumerator nested)yield return AwaitActual(nested);
    else yield return operation.Current;
   }
  }
  private static IEnumerator LoadActual(string kind,string path,TownAssetStore store,TownAssetCatalog town,TownProductionObjectCatalog props,TownDistantActorCatalog far)
  {
   string resource=null;
   if(kind=="Model")
   {
    foreach(var row in town.Actors??Array.Empty<TownActorAsset>())if(row.Model==path)resource=row.Resource;
    foreach(var row in town.AlternateActors??Array.Empty<TownActorAsset>())if(row.Model==path)resource=row.Resource;
    resource??=Find(props.Models,path)??Find(far.Models,path);Assert.That(resource,Is.Not.Null,"Unmapped original source Model request "+path);yield return store.LoadAsync<GameObject>(resource);
   }
   else if(kind=="Animation")
   {resource=Find(town.Animations,path);Assert.That(resource,Is.Not.Null,"Unmapped original source Animation request "+path);yield return store.LoadAsync<UrhoAnimationAsset>(resource);}
   else if(kind=="Material")
   {resource=Find(town.ReadinessMaterials,path)??Find(town.Materials,path)??Find(props.Materials,path)??Find(far.Materials,path);Assert.That(resource,Is.Not.Null,"Unmapped original source Material request "+path);yield return store.LoadAsync<Material>(resource);}
   else Assert.Fail("Unexpected original readiness resource kind "+kind);
  }
  [UnityTest]public IEnumerator NearPoseWaitsForActualUnityModelAnimationAndMaterialAsyncCompletion()
  {
   using var vm=new NativeLuaState();vm.Execute(Source("LegacyAuthority.lua"));vm.Execute("(function()\n"+Source("LegacySpatial.lua")+"\nend)();return ''");
   vm.Execute("SDK=(function()\n"+Source("LegacyProductionObjects.lua")+"\nend)();SDK.Configure(cjson.decode("+Quote(Source("LegacyProductionObjectsData"))+"));Far=(function()\n"+Source("LegacyDistantActors.lua")+"\nend)();Far.Configure(SDK,cjson.decode("+Quote(Source("LegacyDistantActorsData"))+"),{readyResources={}});Near=(function()\n"+Source("LegacyActorReadiness.lua")+"\nend)();Near.Configure(SDK,cjson.decode("+Quote(Source("LegacyActorReadinessData"))+"),{stream=Far});s={world={},time=0};d=require('scheme1.SkinnedActors').Definition('utSerf');p={mode='walk',visible=true,position={0,0,0},direction='S',time=0,distance=0,carry='wtTimber'};Far.Begin(s);Near.Begin(s);assert(not Near.Probe(17,d,p));return ''");
   var town=Resources.Load<TownAssetCatalog>("Town/catalog");var props=Resources.Load<TownProductionObjectCatalog>("ProductionObjects/catalog");var far=Resources.Load<TownDistantActorCatalog>("DistantActors/catalog");Assert.That(town,Is.Not.Null);Assert.That(props,Is.Not.Null);Assert.That(far,Is.Not.Null);
   var store=new TownAssetStore();bool ready=false;int loadedModel=0,loadedAnimation=0,loadedMaterial=0;
   for(int tick=0;tick<80;tick++)
   {
    var frame=(LuaTable)ExactSaveCodec.Decode(vm.Execute("Far.Begin(s);Near.Begin(s);Near.Probe(17,d,p);return require('platform.Codec').Encode(Near.Frame(),1)")).Data;
    ready=(bool)frame.Table("actors").Table("17").Get("ready");if(ready)break;
    foreach(var value in frame.Table("requests").Values)
    {
     var row=(LuaTable)value;string kind=(string)row.Get("kind"),path=(string)row.Get("path"),key=(string)row.Get("key");
     Assert.That(vm.Execute("return tostring(Near.Frame().actors['17'].ready)"),Is.EqualTo("false"),"Loading a partial set cannot unlock the pose");
     yield return AwaitActual(LoadActual(kind,path,store,town,props,far));
     // The source callback receives a key only after the Unity asset and its
     // serialized dependencies have truly finished loading.
     vm.Execute("Near.ResourcesReady({"+Quote(key)+"});return ''");if(kind=="Model")loadedModel++;else if(kind=="Animation")loadedAnimation++;else if(kind=="Material")loadedMaterial++;
    }
    yield return null;
   }
   Assert.That(ready,Is.True);Assert.That(loadedModel,Is.GreaterThan(0));Assert.That(loadedAnimation,Is.GreaterThan(0));Assert.That(loadedMaterial,Is.GreaterThan(0));LogAssert.NoUnexpectedReceived();
  }
 }
}
