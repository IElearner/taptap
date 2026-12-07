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
 public sealed class RoomRecordingTests
 {
  private static string Quote(string value){string eq="=";while(value.Contains("]"+eq+"]"))eq+="=";return "["+eq+"[\n"+value+"]"+eq+"]";}
  private static string Source(string path){var text=Resources.Load<TextAsset>(path);Assert.That(text,Is.Not.Null,"Missing staged original room resource "+path);return text.text;}
  [Test]public void OriginalInnGraphRendersAndSharedUtensilHasOneVisibleOwner()
  {
   using var vm=new NativeLuaState();vm.Execute(Source("LegacyAuthority.lua"));
   vm.Execute("(function()\n"+Source("LegacySpatial.lua")+"\nend)();return ''");
   vm.Execute("__sdk=(function()\n"+Source("LegacyProductionObjects.lua")+"\nend)();__sdk.Configure(cjson.decode("+Quote(Source("LegacyProductionObjectsData"))+"));__rooms=(function()\n"+Source("LegacyRooms.lua")+"\nend)();__rooms.Configure(__sdk);__mk_files['saves/peace-population-300.json']="+Quote(Source("Reviews/peace300"))+";__n=assert(require('game.Persistence').ReadPeace300Review());__s={world=__n.view,native=__n,buildings={},time=__n.view.tick*.1};for id,b in pairs(__s.world.buildings)do __s.buildings[id]={building=b,definition=require('scheme1.World').Definition(b)}end;return ''");
   string before=vm.Execute("return require('platform.Codec').Encode({world=require('sim.Game').Snapshot(__n.authority),actors=__n.actors,cargo=__n.cargo},1)");
   var result=(LuaTable)ExactSaveCodec.Decode(vm.Execute("__rooms.BeforeActors(__s);local frame=__rooms.Frame(__s,{});local chosen,key;for id,view in pairs(__rooms.Views())do if view.dining then for _,seat in ipairs(view.dining)do if seat.occupied and seat.spoon then chosen=id;key=seat.spoon.key;break end end end;if chosen then break end end;assert(chosen,'Real review has no occupied dining seat');return require('platform.Codec').Encode({frame={rooms={[tostring(chosen)]=frame.rooms[tostring(chosen)]},heldSourceNodes={}},key=key},1)")).Data;
   byte[] geometry=vm.ExecuteBytes("return __sdk.Geometry()");byte[] empty=vm.ExecuteBytes("return __sdk.Geometry()");var root=new GameObject("RoomGraphTest");
   try
   {
    var catalog=Resources.Load<TownProductionObjectCatalog>("ProductionObjects/catalog");Assert.That(catalog,Is.Not.Null);
    var view=root.AddComponent<TownRoomView>();view.Bind(catalog,new TownAssetStore());var frame=result.Table("frame");string key=(string)result.Get("key");
    view.Apply(frame,geometry);Assert.That(root.GetComponentsInChildren<MeshRenderer>(true).Length,Is.GreaterThan(0));
    var parked=root.GetComponentsInChildren<Transform>(true).Single(x=>x.name=="OriginalSDK-"+key);Assert.That(parked.gameObject.activeSelf,Is.True);
    view.Apply(frame,empty,new[]{key});Assert.That(parked.gameObject.activeSelf,Is.False,"The attached utensil must not also remain parked.");
    view.Apply(frame,empty);Assert.That(parked.gameObject.activeSelf,Is.True,"Original parked utensil must return after hand ownership ends.");
    Assert.That(vm.Execute("return require('platform.Codec').Encode({world=require('sim.Game').Snapshot(__n.authority),actors=__n.actors,cargo=__n.cargo},1)"),Is.EqualTo(before));
   }
   finally{UnityEngine.Object.DestroyImmediate(root);}
  }
 }
}
