// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using System.Linq;
using MerchantKnights.Core;
using NUnit.Framework;
using UnityEngine;
namespace MerchantKnights.Tests
{
 public sealed class ThoughtsPresentationBridgeTests
 {
  sealed class Files:ISaveFiles
  {
   readonly Dictionary<string,string> rows=new Dictionary<string,string>();public bool Exists(string n)=>rows.ContainsKey(n);public string Read(string n)=>rows[n];public void Write(string n,string v)=>rows[n]=v;
  }
  static string Source(string name)=>Resources.Load<TextAsset>(name).text;
  static LuaTable Json(string value)=>(LuaTable)ExactSaveCodec.Decode(value).Data;
  static string CheckedInterface()=>"local install=(function()\n"+Source("LegacyInterface.lua")+@"
end)();return function(host)
 install(host)
 local start=host.StartTown
 host.StartTown=function(...)
  start(...);local extra=host.Extra
  host.Extra=function()
   local out=extra();local s=__mk_presentation.State()
   for id,p in pairs(s.poses or{})do
    if p.visible~=false and p.mode~='dine'and require('game.UnitThoughts').Kind(s.native.authority,s.native.authority.units[id])=='bread'then
     out.testThoughtTarget=id;out.testThoughtCamera={focusX=p.position[1],focusY=p.position[2],focusZ=p.position[3],yaw=30,pitch=32,span=20};break
    end
   end
   return out
  end
 end
 local C=require('platform.Codec');local original=host.TownThoughts;local index=0;local expectedPoints,expectedPoses
 -- UnitThoughts reads these fields and assigns only inView. Copy position values
 -- so a mistaken write through the shallow position alias cannot hide itself.
 local function reachable(source)
  local rows={}
  for id,p in pairs(source)do
   local at={};for key,value in pairs(p.position)do at[key]=value end
   rows[id]={position=at,mode=p.mode,visible=p.visible,inView=p.inView}
  end
  return rows
 end
 host.TownThoughts=function(poses,points,camera)
  local source=__mk_presentation.State().poses;local before=reachable(source)
  if index%2==0 then
   -- The expected input really enters through the old C# JSON -> original Codec.Decode API.
   expectedPoints=C.Decode(C.Encode(points,1));expectedPoses=C.Decode(C.Encode(poses,1))
  else
   assert(C.Exact(points,expectedPoints),'Numeric literal points differ in kind/key/value/double bits from original Codec input')
   assert(C.Exact(poses,expectedPoses),'Presentation three-field copy differs from the actual Frame rows')
  end
  index=index+1;local result=original(poses,points,camera)
  if index==1 then assert(#__mk_presentation.State().hud.visibleThoughts>0,'Actual hungry unit must produce a source thought bubble')end
  assert(C.Exact(before,reachable(source)),'Thought updater mutated reachable live pose fields')
  return result
 end
end";
  [TestCase(false)][TestCase(true)]
  public void Actual300ThoughtsKeepCompleteUiSnapshotAndWorldActorsCargoExact(bool binary)
  {
   using var a=new LuaAuthority(Source("LegacyAuthority.lua"),true);
   using var ui=a.CreateInterface(Source("LegacyFrontend.lua"),CheckedInterface(),new GenerationSaveStore(new Files()));
   a.EnablePresentation(Source("LegacyPresentation.lua"));a.EnableGeometryRecording(Source("LegacyGraphics.lua"));a.OpenPeace300Review(Source("Reviews/peace300"));
   if(binary)ui.EnablePresentationBinary(Source("LegacyPresentationBinary.lua"));
   ui.StartTown(1280,960);var frame=Json(a.PresentationFrame(0));Assert.That(frame.Table("units").Count,Is.EqualTo(300));
   var poses=new LuaTable();var points=new LuaTable();
   foreach(var entry in frame.Table("units"))
   {
    var row=(LuaTable)entry.Value;poses[entry.Key]=new LuaTable{{"position",row.Table("position")},{"mode",row.Get("mode")},{"visible",row.Get("visible")??true}};
    long id=(long)entry.Key;points[entry.Key]=new LuaTable{{"x",.12+(id%13)*.055},{"y",.15+(id%7)*.09}};
   }
   string before=a.Snapshot();var fixture=ui.RefreshTown().Table("extra");
   var camera=fixture.Table("testThoughtCamera");long target=fixture.Integer("testThoughtTarget");
   // Pairs cover ordinary bubble visibility, drawer state and extreme numeric inputs.
   for(int pass=0;pass<3;pass++)
   {
    if(pass==1)ui.TownPage("army");
    if(pass==2)
    {
     points[long.MinValue]=new LuaTable{{"x",BitConverter.Int64BitsToDouble(long.MinValue)},{"y",double.Epsilon}};
     points[long.MaxValue]=new LuaTable{{"x",-double.Epsilon},{"y",double.MaxValue}};
     points[9007199254740993L]=new LuaTable{{"x",1.0},{"y",-1.0}};
     points[target]=new LuaTable{{"x",BitConverter.Int64BitsToDouble(long.MinValue)},{"y",double.Epsilon}};
    }
    var old=ui.TownThoughts(poses,points,camera);var current=ui.TownThoughtsFromPresentation(points,camera);
    Assert.That(ExactSaveCodec.Exact(current,old),Is.True,"Complete widget tree/uid/events/extra/actions/writes/measurements must match.");
   }
   foreach(double invalid in new[]{double.NaN,double.PositiveInfinity,double.NegativeInfinity})
   {var bad=new LuaTable{{1L,new LuaTable{{"x",invalid},{"y",0.0}}}};Assert.Throws<ArgumentOutOfRangeException>(()=>ui.TownThoughtsFromPresentation(bad,camera));}
   Assert.That(a.Snapshot(),Is.EqualTo(before));a.Check();
  }
 }
}
