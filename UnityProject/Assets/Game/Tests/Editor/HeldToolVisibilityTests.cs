// SPDX-License-Identifier: AGPL-3.0-only
using System.IO;
using System.Linq;
using MerchantKnights.Core;
using MerchantKnights.Runtime;
using NUnit.Framework;
using UnityEngine;
namespace MerchantKnights.Tests
{
 public sealed class HeldToolVisibilityTests
 {
  private static string Quote(string s){string eq="=";while(s.Contains("]"+eq+"]"))eq+="=";return "["+eq+"[\n"+s+"]"+eq+"]";}
  private static string Source(string name)=>Resources.Load<TextAsset>(name).text;
  [Test]public void RealRoomHeldToolUsesOneVisibleOwnerAndReturnsToItsOriginalParking()
  {
   using var vm=new NativeLuaState();vm.Execute(Source("LegacyAuthority.lua"));vm.Execute("(function()\n"+Source("LegacySpatial.lua")+"\nend)();return ''");
   vm.Execute("SDK=(function()\n"+Source("LegacyProductionObjects.lua")+"\nend)();SDK.Configure(cjson.decode("+Quote(Source("LegacyProductionObjectsData"))+"));R=(function()\n"+Source("LegacyRooms.lua")+"\nend)();R.Configure(SDK);__mk_files['saves/peace-population-300.json']="+Quote(Source("Reviews/peace300"))+";n=assert(require('game.Persistence').ReadPeace300Review());return ''");
   string fixture=File.ReadAllText(Path.GetFullPath("../Tools/held_tool_visibility_fixture.lua"));
   var data=(LuaTable)ExactSaveCodec.Decode(vm.Execute("local fixture=(function()\n"+fixture+"\nend)();return require('platform.Codec').Encode(fixture(SDK,R,n),1)")).Data;
   Assert.That(data.Get("authorityUnchanged"),Is.EqualTo(true));string key=(string)data.Get("nodeKey");
   var root=new GameObject("ActualRoomHeldToolVisibility");
   try
   {
    var catalog=Resources.Load<TownProductionObjectCatalog>("ProductionObjects/catalog");Assert.That(catalog,Is.Not.Null);var store=new TownAssetStore();
    var room=root.AddComponent<TownRoomView>();room.Bind(catalog,store);var held=root.AddComponent<TownProductionObjectView>();held.Bind(catalog,store);
    byte[] geometry=vm.ExecuteBytes("return SDK.Geometry()");byte[] empty=vm.ExecuteBytes("return SDK.Geometry()");
    room.Apply(data.Table("heldRoom"),geometry,new[]{key});held.BeginFrame();var graph=data.Table("shown");held.ApplyGraph("hand",graph.Table("graph"),key,root.transform,true,false);held.EndFrame();
    var owners=root.GetComponentsInChildren<Transform>(true).Where(x=>x.name=="OriginalSDK-"+key).ToArray();Assert.That(owners.Length,Is.EqualTo(2));Assert.That(owners.Count(x=>x.gameObject.activeInHierarchy),Is.EqualTo(1),"The shared tool must render in the hand while the parked copy is hidden.");
    Assert.That(owners.Single(x=>x.gameObject.activeInHierarchy).GetComponentsInChildren<MeshRenderer>(false).Length,Is.GreaterThan(0),"Borrowed graph must contain the actual imported tool mesh.");
    held.BeginFrame();held.EndFrame();room.Apply(data.Table("parkedRoom"),empty);
    owners=root.GetComponentsInChildren<Transform>(true).Where(x=>x.name=="OriginalSDK-"+key).ToArray();Assert.That(owners.Count(x=>x.gameObject.activeInHierarchy),Is.EqualTo(1),"After release the same source tool must return to visible parking.");
   }
   finally{UnityEngine.Object.DestroyImmediate(root);}
  }
 }
}
