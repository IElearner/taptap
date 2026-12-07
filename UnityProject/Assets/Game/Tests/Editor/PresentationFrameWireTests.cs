// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Text;
using MerchantKnights.Core;
using MerchantKnights.Runtime;
using NUnit.Framework;
using UnityEngine;
namespace MerchantKnights.Tests
{
 public sealed class PresentationFrameWireTests
 {
  [Test]public void SameActual300PersonFramePreservesEveryFieldAndNumericBitAcrossBothTransports()
  {
   var root=new GameObject("ActualPresentationWireParity");var cameraRoot=new GameObject("ActualPresentationWireCamera");
   var camera=cameraRoot.AddComponent<Camera>();var rig=cameraRoot.AddComponent<TownCameraRig>();rig.Camera=camera;
   var session=root.AddComponent<TownSession>();session.AutoStart=false;session.BundledReview=true;session.EnableOriginalInterface=true;session.CameraRig=rig;
   try
   {
    session.InitializeSynchronously();string before=session.Authority.Snapshot();
    // Capture JSON and binary from the very same source table, so another
    // projection/pump/frame cannot advance source readiness or material state.
    string source=Resources.Load<TextAsset>("LegacyPresentationBinary.lua").text;
    string paired="local M=(function()\n"+source+"\nend)();local encode=M.Encode;M.Encode=function(value)local json=require('platform.Codec').Encode(value,1);return string.pack('<I4',#json)..json..encode(value)end;return M";
    session.Authority.EnablePresentationBinary(paired);byte[] bytes=session.Authority.PresentationFrameBinary(0,false,0,2000000);
    int count=bytes[0]|bytes[1]<<8|bytes[2]<<16|bytes[3]<<24;Assert.That(count,Is.GreaterThan(0));Assert.That(count,Is.LessThan(bytes.Length-4));
    var json=(LuaTable)ExactSaveCodec.Decode(Encoding.UTF8.GetString(bytes,4,count)).Data;var binary=new byte[bytes.Length-count-4];Array.Copy(bytes,count+4,binary,0,binary.Length);var actual=PresentationBinaryCodec.DecodeTable(binary);
    Assert.That(actual.Table("units").Count,Is.EqualTo(300));Assert.That(actual.Table("buildings").Count,Is.EqualTo(118));
    Assert.That(ExactSaveCodec.Exact(actual,json),Is.True,"No presentation field, integer kind, double bit or UTF-8 value may change.");
    Assert.That(PresentationBinaryCodec.Encode(actual),Is.EqualTo(binary),"Canonical wire order must match the original Codec key order.");
    Assert.That(((LuaTable)ExactSaveCodec.Decode(session.Authority.PresentationFrame(0)).Data).Table("units").Count,Is.EqualTo(300),"Existing JSON API must remain valid.");
    Assert.That(session.Authority.Snapshot(),Is.EqualTo(before),"Changing transport cannot change world/actors/cargo.");
   }
   finally{UnityEngine.Object.DestroyImmediate(root);UnityEngine.Object.DestroyImmediate(cameraRoot);}
  }
 }
}
