// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Linq;
using MerchantKnights.Core;
using MerchantKnights.Runtime;
using NUnit.Framework;
using UnityEngine;
using UnityEngine.TestTools;
namespace MerchantKnights.Tests
{
 public sealed class MeadowRecordingTests
 {
  [OneTimeSetUp]public void Prepare()=>MerchantKnights.Editor.PrepareMeadowCatalog.Run();
  static string Quote(string text)=>"[====["+text+"]====]";
  static void Load(NativeLuaState vm,string variable,string resource)=>vm.Execute(variable+"=(function()\n"+Resources.Load<TextAsset>(resource).text+"\nend)();return ''");
  [Test]public void OriginalDecoratorsKeepOneChunkBudgetDragFadeAndAuthorityThenRenderTheirRealForms()
  {
   using var vm=new NativeLuaState();vm.Execute(Resources.Load<TextAsset>("LegacyAuthority.lua").text);Load(vm,"p","LegacyPresentation.lua");Load(vm,"g","LegacyGraphics.lua");Load(vm,"m","LegacyMeadow.lua");
   vm.Execute("m.Configure(cjson.decode("+Quote(Resources.Load<TextAsset>("LegacyMeadowData").text)+"));n=require('scheme1.NativeSession').New{mode='peace',difficulty='normal',seed=17};w=n.view;g.Terrain(w);g.Instances(w);assert(g.FoliageEnvironment,'Original Environment getter not integrated');local b;for _,v in pairs(w.buildings)do if v.type=='htInn'then b=v;break end end;assert(b);local x,z=require('scheme1.World').Center(b);s={world=w,focusX=x,focusZ=z,span=14,daylight=1,options={quality='high'},cameraMoving=true};function saved()return require('platform.Codec').Encode({world=require('sim.Game').Snapshot(n.authority),actors=n.actors,cargo=n.cargo},7)end;function meadow()return m.Frame(s,g.Environment(w),g.FoliageEnvironment(w),g)end;return ''");
   string before=vm.Execute("return saved()");vm.Execute("local f=meadow();assert(f.audit.tuftChunks==0 and f.audit.river.chunks==0);s.cameraMoving=false;local t,b=0,0;for i=1,16 do local f=meadow();assert(f.audit.tuftChunks-t<=1 and f.audit.river.builds-b<=1);t=f.audit.tuftChunks;b=f.audit.river.builds end;assert(t==9 and b==9);return ''");
   Assert.That(vm.ExecuteBytes("return m.Geometry()").Length,Is.GreaterThan(8),"Entry warming must retain all unconsumed source chunks");vm.Execute("meadow();return ''");Assert.That(vm.ExecuteBytes("return m.Geometry()").Length,Is.EqualTo(8));
   vm.Execute("m.Reset();return ''");var frame=(LuaTable)ExactSaveCodec.Decode(vm.Execute("return require('platform.Codec').Encode(meadow(),1)")).Data;var geometry=vm.ExecuteBytes("return m.Geometry()");var chunks=RecordedGeometry.Decode(geometry);
   Assert.That(chunks.Length,Is.GreaterThan(9));Assert.That(chunks.All(c=>c.Name.StartsWith("OriginalNearMeadow/",StringComparison.Ordinal)),Is.True);Assert.That(chunks.SelectMany(c=>c.Groups).All(v=>v.Count%3==0),Is.True);
   Assert.That(frame.Table("audit").Table("river").Count,Is.GreaterThan(0));Assert.That(vm.Execute("return saved()"),Is.EqualTo(before));
   var root=new GameObject("OriginalMeadowTest");
   try
   {
    var view=root.AddComponent<TownMeadowView>();var catalog=Resources.Load<TownMeadowCatalog>("Meadow/catalog");Assert.That(catalog.Materials.Length,Is.EqualTo(3));view.Bind(catalog,new TownAssetStore());view.Apply(frame,geometry);Assert.That(view.VertexCount,Is.GreaterThan(10000));Assert.That(view.GetComponentsInChildren<Collider>().Length,Is.Zero);
    vm.Execute("s.span=48;return ''");frame=(LuaTable)ExactSaveCodec.Decode(vm.Execute("return require('platform.Codec').Encode(meadow(),1)")).Data;view.Apply(frame,vm.ExecuteBytes("return m.Geometry()"));float fade=(float)Convert.ToDouble(frame.Table("audit")["fade"]);Assert.That(fade,Is.InRange(.01f,.99f));Assert.That(root.GetComponentsInChildren<Renderer>().Where(r=>r.sharedMaterial.HasProperty("_distance_fade")).All(r=>Mathf.Abs(r.sharedMaterial.GetFloat("_distance_fade")-fade)<.00001f),Is.True);
    vm.Execute("s.span=70;return ''");frame=(LuaTable)ExactSaveCodec.Decode(vm.Execute("return require('platform.Codec').Encode(meadow(),1)")).Data;view.Apply(frame,vm.ExecuteBytes("return m.Geometry()"));Assert.That(view.VertexCount,Is.Zero);Assert.That(vm.Execute("return saved()"),Is.EqualTo(before));LogAssert.NoUnexpectedReceived();
   }
   finally{UnityEngine.Object.DestroyImmediate(root);}
  }
 }
}
