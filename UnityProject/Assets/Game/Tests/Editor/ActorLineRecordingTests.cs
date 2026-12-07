// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Linq;
using MerchantKnights.Core;
using MerchantKnights.Runtime;
using NUnit.Framework;
using UnityEngine;
namespace MerchantKnights.Tests
{
 public sealed class ActorLineRecordingTests
 {
  private static string Quote(string s){string eq="=";while(s.Contains("]"+eq+"]"))eq+="=";return "["+eq+"[\n"+s+"]"+eq+"]";}
  private static string Source(string p){var a=Resources.Load<TextAsset>(p);Assert.That(a,Is.Not.Null,p);return a.text;}
  [Test]public void IsolatedOriginalDrawnBowProducesTwoVisibleSourceCords()
  {
   using var vm=new NativeLuaState();vm.Execute(Source("LegacyAuthority.lua"));
   vm.Execute("(function()\n"+Source("LegacySpatial.lua")+"\nend)();__sdk=(function()\n"+Source("LegacyProductionObjects.lua")+"\nend)();__sdk.Configure(cjson.decode("+Quote(Source("LegacyProductionObjectsData"))+"));__lines=(function()\n"+Source("LegacyActorLines.lua")+"\nend)();__lines.Configure(__sdk);local d=assert(require('scheme1.SkinnedActors').Definition('utBowman'));local bow=__sdk.CreateProp('bow');local key;for i,w in ipairs(d.equipment)do if w.prop=='bow'then key='weapon'..i end end;assert(key);__actor={definition=d,mode='train',visible=true,pose={mode='train'},objectAttachmentNodes={[key]=bow}};__final={['1']={attachments={[key]={prop='bow',position={2,3,4},rotationXYZW={0,0,0,1},scale={1,1,1}}},ToolSocketR={position={2.1,3.2,4.3},rotationXYZW={0,0,0,1}}}};return ''");
   var frame=(LuaTable)ExactSaveCodec.Decode(vm.Execute("return require('platform.Codec').Encode(__lines.Frame({[1]=__actor},__final,nil),1)")).Data;
   var root=new GameObject("IsolatedBowLinesTest");
   try
   {
    var view=root.AddComponent<TownProductionObjectView>();view.Bind(Resources.Load<TownProductionObjectCatalog>("ProductionObjects/catalog"),new TownAssetStore());view.BeginFrame();
    var extra=(LuaTable)frame.Table("extras")["1"];view.ApplyGraph("lines",extra.Table("graph"),(string)extra.Get("nodeKey"),root.transform,false,false);view.EndFrame();
    var graph=extra.Table("graph");var cords=graph.Values.Cast<LuaTable>().Where(r=>(r.Get("name")as string??"").StartsWith("BowString",StringComparison.Ordinal)).ToArray();Assert.That(cords.Length,Is.EqualTo(2));
    foreach(var cord in cords)
    {
     var transform=view.FindNode("lines",(string)cord.Get("key"));Assert.That(transform,Is.Not.Null);Assert.That(transform.gameObject.activeInHierarchy,Is.True);Assert.That(transform.GetComponentsInChildren<MeshRenderer>(true).Length,Is.GreaterThan(0));
     Assert.That(Vector3.Distance(transform.position,TownValues.Vector(cord.Table("position"))),Is.LessThan(.00001f));Assert.That(transform.lossyScale.z,Is.EqualTo(TownValues.Number(cord.Table("scale")[3L])).Within(.00001f));
    }
   }
   finally{UnityEngine.Object.DestroyImmediate(root);}
  }
 }
}
