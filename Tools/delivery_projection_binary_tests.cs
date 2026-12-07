// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Text;
using MerchantKnights.Core;
using MerchantKnights.Runtime;
using NUnit.Framework;
using UnityEngine;

namespace MerchantKnights.Tests
{
 public sealed class PresentationProjectionWireTests
 {
  private static string Source(string name)
  {
   var source=Resources.Load<TextAsset>(name);Assert.That(source,Is.Not.Null,name);return source.text;
  }
  // Wrap the encoder once: JSON and binary are taken from the identical table,
  // without evaluating or pumping the source a second time for the comparison.
  private static string Encoder(bool paired)
  {
   string body="local M=(function()\n"+Source("LegacyPresentationBinary.lua")+"\nend)();";
   if(paired)body+="local encode=M.Encode;M.Encode=function(value)local json=require('platform.Codec').Encode(value,1);return string.pack('<I4',#json)..json..encode(value)end;";
   return body+"if __mk_graphics then __mk_graphics.Binary(M.Encode)end;if __mk_deposits then __mk_deposits.Binary(M.Encode)end;return M";
  }
  private static LuaTable SameTable(byte[] bytes)
  {
   Assert.That(bytes.Length,Is.GreaterThan(4));int size=bytes[0]|bytes[1]<<8|bytes[2]<<16|bytes[3]<<24;
   Assert.That(size,Is.GreaterThan(0));Assert.That(size,Is.LessThan(bytes.Length-4));
   var expected=(LuaTable)ExactSaveCodec.Decode(Encoding.UTF8.GetString(bytes,4,size)).Data;
   var wire=new byte[bytes.Length-size-4];Array.Copy(bytes,size+4,wire,0,wire.Length);
   var actual=PresentationBinaryCodec.DecodeTable(wire);
   Assert.That(ExactSaveCodec.Exact(actual,expected),Is.True,"All fields, key/value kinds, Int64 values, double bits and UTF-8 must survive.");
   Assert.That(PresentationBinaryCodec.Encode(actual),Is.EqualTo(wire),"Original numeric-then-UTF8 key order must be retained.");return actual;
  }
  private static LuaTable Json(string text)=>(LuaTable)ExactSaveCodec.Decode(text).Data;

  [Test]public void Actual300EnvironmentDepositsConstructionAndPostBoneAuxPreserveTheSameTableAndSessionStillAdvances()
  {
   var root=new GameObject("ActualAuxiliaryWireParity");var cameraRoot=new GameObject("ActualAuxiliaryWireCamera");
   var camera=cameraRoot.AddComponent<Camera>();var rig=cameraRoot.AddComponent<TownCameraRig>();rig.Camera=camera;
   var session=root.AddComponent<TownSession>();session.AutoStart=false;session.BundledReview=true;session.EnableOriginalInterface=true;session.CameraRig=rig;
   try
   {
    session.InitializeSynchronously();var a=session.Authority;string before=a.Snapshot();a.EnablePresentationBinary(Encoder(true));
    Assert.That(SameTable(a.EnvironmentInstancesBinary()).Table("instances").Count,Is.GreaterThan(0));
    Assert.That(Json(a.EnvironmentInstances()).Table("instances").Count,Is.GreaterThan(0),"The public JSON API must remain usable.");
    SameTable(a.ConstructionFrameBinary(0));Json(a.ConstructionFrame(0));
    a.ResetAuxiliaryViews();Json(a.DepositFrame());byte[] originalGeometry=a.DepositGeometry();Assert.That(originalGeometry.Length,Is.GreaterThan(8));
    a.ResetAuxiliaryViews();var deposits=SameTable(a.DepositFrameBinary());Assert.That(deposits.Table("audit").Table("deposits").Count,Is.EqualTo(56));
    Assert.That(a.DepositGeometry(),Is.EqualTo(originalGeometry),"Transport cannot change original full MKG2 geometry.");
    SameTable(a.DepositFrameBinary());Assert.That(a.DepositGeometry().Length,Is.EqualTo(8),"Unchanged binary reads cannot dirty or resend the source geometry.");
    var empty=new LuaTable();var aux=SameTable(a.FinalizeActorPresentationBinary(empty,empty,empty));
    aux.Table("lines");aux.Table("effects");aux.Table("moneyHouse");Json(a.FinalizeActorPresentation(empty,empty,empty));
    Assert.That(a.Snapshot(),Is.EqualTo(before),"Projection transports must preserve the complete authority/actor/cargo snapshot.");
    // The paired test envelope is deliberately removed before ordinary Runtime
    // calls; Advance exercises the production MKP1 path, not the test wrapper.
    a.EnablePresentationBinary(Encoder(false));Assert.DoesNotThrow(()=>session.Advance(.1));a.Check();
    Assert.That(session.Ready,Is.True);
    Assert.That(Json(a.PresentationFrame(0)).Table("units").Count,Is.EqualTo(300));
   }
   finally{UnityEngine.Object.DestroyImmediate(root);UnityEngine.Object.DestroyImmediate(cameraRoot);}
  }

  [Test]public void LegalNonemptyConstructionKeepsFullFieldsAndOriginalGeometryPublication()
  {
   using var a=new LuaAuthority(Source("LegacyAuthority.lua"),true);a.EnablePresentation(Source("LegacyPresentation.lua"));a.NewGame("peace","normal",17);
   a.EnablePresentationBinary(Encoder(true));a.EnableGeometryRecording(Source("LegacyGraphics.lua"));
   Assert.That(a.Command(new LuaTable{{"kind","planBuilding"},{"houseType","htWoodcutters"},{"x",11L},{"y",8L}}),Is.True);
   string before=a.Snapshot();var site=SameTable(a.ConstructionFrameBinary(0));Assert.That(site.Table("sites").Count,Is.GreaterThan(0));
   Assert.That(a.ConstructionGeometry().Length,Is.GreaterThan(8));
   Assert.That(ExactSaveCodec.Exact(site,Json(a.ConstructionFrame(0))),Is.True);
   SameTable(a.ConstructionFrameBinary(0));Assert.That(a.ConstructionGeometry().Length,Is.EqualTo(8));
   Assert.That(a.Snapshot(),Is.EqualTo(before));a.Check();
   // Actual delivered-stock / assembly-stage progression remains covered by
   // InteractionGeometryTests.ActualLegalConstructionUsesPartialOriginalMeshPrefixes.
  }
 }
}
