// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Linq;
using MerchantKnights.Core;
using MerchantKnights.Runtime;
using NUnit.Framework;
using UnityEngine;
namespace MerchantKnights.Tests
{
 public sealed class MoneyHouseRecordingTests
 {
  private static string Quote(string s){string eq="=";while(s.Contains("]"+eq+"]"))eq+="=";return "["+eq+"[\n"+s+"]"+eq+"]";}
  private static string Source(string p){var v=Resources.Load<TextAsset>(p);Assert.That(v,Is.Not.Null,p);return v.text;}
  [Test]public void ActualPaidExchangeClerkUsesOriginalGenericSkeletonAndTrayFollowsActualCargoSocket()
  {
   using var vm=new NativeLuaState();vm.Execute(Source("LegacyAuthority.lua"));vm.Execute("(function()\n"+Source("LegacySpatial.lua")+"\nend)();__sdk=(function()\n"+Source("LegacyProductionObjects.lua")+"\nend)();__sdk.Configure(cjson.decode("+Quote(Source("LegacyProductionObjectsData"))+"));__rooms=(function()\n"+Source("LegacyRooms.lua")+"\nend)();__rooms.Configure(__sdk);__money=(function()\n"+Source("LegacyMoneyHouse.lua")+"\nend)();__money.Configure(__sdk,cjson.decode("+Quote(Source("LegacyMoneyHouseData"))+"));__mk_files['saves/peace-population-300.json']="+Quote(Source("Reviews/peace300"))+";local N=require('scheme1.NativeSession');__n=assert(require('game.Persistence').ReadPeace300Review());local W=require('scheme1.World');__world=setmetatable({buildings={[4]=__n.view.buildings[4]}},{__index=__n.view});__s={native=__n,world=__world,time=__n.authority.tick*require('reborn.Game').stepSeconds,options={releaseGame=true},buildings={[4]={building=__world.buildings[4],definition=W.Definition(__world.buildings[4])}}};__rooms.BeforeActors(__s);__money.Update(__s,__rooms.Views());local count=#__n.authority.events;assert(N.Command(__n,'buy',{buildingId=4,ware='wtFish',count=1}));local found;for i=1,180 do N.Step(__n);for j=count+1,#__n.authority.events do local e=__n.authority.events[j];if e.kind=='resourceBought'and e.buildingId==4 and e.ware=='wtFish'then found=true;break end end;if found then break end end;assert(found);__world.buildings[4]=__n.view.buildings[4];__s.time=__n.authority.tick*require('reborn.Game').stepSeconds;__rooms.BeforeActors(__s);__money.Update(__s,__rooms.Views());local v=__money.Views()[4].source;__s.time=v.started+1.8+v.outward.duration+1.6+v.returning.duration*.5;__money.Update(__s,__rooms.Views());return ''");
   string before=vm.Execute("return require('platform.Codec').Encode({world=require('sim.Game').Snapshot(__n.authority),actors=__n.actors,cargo=__n.cargo},1)");
   var frame=(LuaTable)ExactSaveCodec.Decode(vm.Execute("return require('platform.Codec').Encode(__money.Frame(),1)")).Data;var row=(LuaTable)frame.Table("houses")["4"];Assert.That(row.Get("held"),Is.True);
   var root=new GameObject("OriginalPaidExchangeTest");
   try
   {
    var view=root.AddComponent<TownMoneyHouseView>();view.Bind(Resources.Load<TownMoneyHouseCatalog>("MoneyHouse/catalog"),new TownAssetStore());view.Apply(frame);
    Assert.That(root.GetComponentsInChildren<SkinnedMeshRenderer>(true).Length,Is.GreaterThan(0),"The original cashier must actually render its original Generic model.");
    var sockets=view.CaptureCargoSockets();Assert.That(sockets.ContainsKey("4"),Is.True);var socket=(LuaTable)sockets["4"];var expected=TownValues.Vector(socket.Table("position"));
    var attached=(LuaTable)ExactSaveCodec.Decode(vm.Execute("return require('platform.Codec').Encode(__money.AfterBones(require('platform.Codec').Decode("+Quote(ExactSaveCodec.Encode(sockets))+")),1)")).Data;view.Apply(attached);
    var house=(LuaTable)attached.Table("houses")["4"];string tray=(string)house.Table("graph").Values.Cast<LuaTable>().Single(x=>(x.Get("name")as string)=="ExchangeGoods").Get("key");
    Assert.That(Vector3.Distance(view.Node("4",tray).position,expected),Is.LessThan(.0001f),"Original MoneyHouseVisual.Attach must use the actually sampled CargoSocket world point.");
    Assert.That(vm.Execute("return require('platform.Codec').Encode({world=require('sim.Game').Snapshot(__n.authority),actors=__n.actors,cargo=__n.cargo},1)"),Is.EqualTo(before));
   }
   finally{UnityEngine.Object.DestroyImmediate(root);}
  }
 }
}
