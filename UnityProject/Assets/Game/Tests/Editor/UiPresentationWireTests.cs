// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Text;
using MerchantKnights.Core;
using NUnit.Framework;
using UnityEngine;
namespace MerchantKnights.Tests
{
 public sealed class UiPresentationWireTests
 {
  static string Source(string name)=>Resources.Load<TextAsset>(name).text;
  static LuaTable Find(LuaTable node,string id)
  {
   if(node.Table("props").Get("id")as string==id)return node;
   foreach(LuaTable child in node.Table("children").Values){var row=Find(child,id);if(row!=null)return row;}return null;
  }
  [Test]public void ActualMenuSnapshotsPreserveTheIdenticalFullTableAcrossSizesCallbacksAndStorageYield()
  {
   using var vm=new NativeLuaState();vm.Execute(Source("LegacyAuthority.lua"));
   vm.Execute("__mk_frontend=(function()\n"+Source("LegacyFrontend.lua")+"\nend)();local B=(function()\n"+Source("LegacyPresentationBinary.lua")+"\nend)();__mk_frontend.Binary(function(value)local json=require('platform.Codec').Encode(value,1);return 'PAIR'..string.pack('<I4',#json)..json..B.Encode(value)end);return ''");
   int pairs=0,storageYields=0;
   LuaTable Run(string command)
   {
    string pending="__mk_frontend.Run(function() "+command+" end)";
    while(true)
    {
     byte[] data=vm.ExecuteBytes(pending+";return __mk_frontend.Snapshot(true)");
     // Storage uses its original potentially-large Codec envelope, without
     // imposing presentation limits on the original generation-save request.
     if(!(data.Length>=8&&data[0]==80&&data[1]==65&&data[2]==73&&data[3]==82))
     {
      var storage=(LuaTable)ExactSaveCodec.Decode(Encoding.UTF8.GetString(data)).Data;
      Assert.That(storage.Get("writeRequest"),Is.TypeOf<LuaTable>());storageYields++;pending="__mk_frontend.ResumeStorage(true)";continue;
     }
     int length=data[4]|data[5]<<8|data[6]<<16|data[7]<<24;Assert.That(length,Is.GreaterThan(0));Assert.That(length,Is.LessThan(data.Length-8));
     var expected=(LuaTable)ExactSaveCodec.Decode(Encoding.UTF8.GetString(data,8,length)).Data;
     var wire=new byte[data.Length-length-8];Array.Copy(data,length+8,wire,0,wire.Length);var actual=PresentationBinaryCodec.DecodeTable(wire);
     Assert.That(ExactSaveCodec.Exact(actual,expected),Is.True,"All widget rows, callback ids, numbers, text, actions and measurements must be identical.");
     Assert.That(PresentationBinaryCodec.Encode(actual),Is.EqualTo(wire));pairs++;return actual;
    }
   }
   var state=Run("__mk_frontend.Start(1280,960,1)");
   foreach(var size in new[]{"1920,1080","844,390","390,844","1280,960"})state=Run("__mk_frontend.Resize("+size+",1)");
   foreach(string id in new[]{"menu-new","mode-conquest","difficulty-master","map-options"})
   {var node=Find(state.Table("root"),id);Assert.That(node,Is.Not.Null,id);state=Run("__mk_frontend.Event("+node.Integer("uid")+",'onClick')");}
   var seed=Find(state.Table("root"),"map-seed");Assert.That(seed,Is.Not.Null);state=Run("__mk_frontend.Event("+seed.Integer("uid")+",'onChange','17')");
   var start=Find(state.Table("root"),"start-campaign");state=Run("__mk_frontend.Event("+start.Integer("uid")+",'onClick')");
   var action=(LuaTable)state.Table("actions")[1L];Assert.That(action.Get("kind"),Is.EqualTo("newGame"));Assert.That(action.Table("value").Integer("seed"),Is.EqualTo(17));
   state=Run("__mk_frontend.Back()");var settings=Find(state.Table("root"),"menu-settings");state=Run("__mk_frontend.Event("+settings.Integer("uid")+",'onClick')");
   var quality=Find(state.Table("root"),"quality-low");state=Run("__mk_frontend.Event("+quality.Integer("uid")+",'onClick')");
   Assert.That(pairs,Is.GreaterThanOrEqualTo(12));Assert.That(storageYields,Is.GreaterThan(0));
  }
 }
}
