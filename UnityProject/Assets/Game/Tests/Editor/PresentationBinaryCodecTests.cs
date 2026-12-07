// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using MerchantKnights.Core;
using NUnit.Framework;
namespace MerchantKnights.Tests
{
 public sealed class PresentationBinaryCodecTests
 {
  static byte[] Wire(params byte[] payload){var r=new byte[payload.Length+8];r[0]=77;r[1]=75;r[2]=80;r[3]=49;uint n=(uint)payload.Length;for(int i=0;i<4;i++)r[4+i]=(byte)(n>>(i*8));Array.Copy(payload,0,r,8,payload.Length);return r;}
  [Test]public void TypedValuesRetainEveryInt64DoubleBitAndUtf8KeyOrdering()
  {
   var data=new LuaTable{{long.MinValue,long.MaxValue},{"negative-zero",BitConverter.Int64BitsToDouble(long.MinValue)},{"one-float",1d},{"one-integer",1L},{"tiny",BitConverter.Int64BitsToDouble(1)},{"text","中文\0\n\"😀"},{"looks-integer","i123"},{"looks-double","f8000000000000000"},{"false",false},{"empty",new LuaTable()},{1L,"number-key"},{"1","string-key"},{"😀",true},{"\ue000",false}};
   var wire=PresentationBinaryCodec.Encode(data);var copy=PresentationBinaryCodec.DecodeTable(wire);
   Assert.That(ExactSaveCodec.Encode(copy),Is.EqualTo(ExactSaveCodec.Encode(data)));Assert.That(BitConverter.DoubleToInt64Bits((double)copy["negative-zero"]),Is.EqualTo(long.MinValue));
   Assert.That(copy["one-float"],Is.TypeOf<double>());Assert.That(copy["one-integer"],Is.TypeOf<long>());
   var keys=new List<object>(copy.Keys);Assert.That(keys.IndexOf("\ue000"),Is.LessThan(keys.IndexOf("😀")),"Original UTF-8 ordering differs from UTF-16 surrogate ordering");
   Assert.That(PresentationBinaryCodec.Decode(PresentationBinaryCodec.Encode(null)),Is.Null);
  }
  [Test]public void InvalidWireCannotAllocateUnboundedTablesOrAcceptBadTypes()
  {
   var cases=new List<byte[]>{new byte[0],Wire(255),Wire(3),Wire(5,255,255,255,255),Wire(6,255,255,255,255),Wire(5,2,0,0,0,192,175),Wire(6,1,0,0,0,2,0),Wire(6,1,0,0,0,0,0),Wire(0,0),Wire(4,0,0,0,0,0,0,240,127),Wire(4,0,0,0,0,0,0,248,127),Wire(6,2,0,0,0,5,1,0,0,0,120,0,5,1,0,0,0,120,2)};
   foreach(var bytes in cases)Assert.Throws<FormatException>(()=>PresentationBinaryCodec.Decode(bytes));
   var trailing=PresentationBinaryCodec.Encode(false);trailing[4]++;Assert.Throws<FormatException>(()=>PresentationBinaryCodec.Decode(trailing));
   Assert.Throws<FormatException>(()=>PresentationBinaryCodec.Encode(double.NaN));Assert.Throws<FormatException>(()=>PresentationBinaryCodec.Encode(double.PositiveInfinity));Assert.Throws<FormatException>(()=>PresentationBinaryCodec.Encode("\ud800"));
   Assert.Throws<FormatException>(()=>PresentationBinaryCodec.Encode(new LuaTable{{true,1L}}));Assert.Throws<FormatException>(()=>PresentationBinaryCodec.Encode(new LuaTable{{1d,1L}}));
   var cycle=new LuaTable();cycle["self"]=cycle;Assert.Throws<FormatException>(()=>PresentationBinaryCodec.Encode(cycle));
  }
  [Test]public void EveryComplexityGateIsEnforcedAndNilPairsCannotHideDuplicates()
  {
   var table=new LuaTable{{"k",new LuaTable{{1L,"value"}}}};var bytes=PresentationBinaryCodec.Encode(table);
   Assert.Throws<FormatException>(()=>PresentationBinaryCodec.Decode(bytes,new PresentationBinaryLimits(maxDepth:2)));
   Assert.Throws<FormatException>(()=>PresentationBinaryCodec.Decode(bytes,new PresentationBinaryLimits(maxNodes:2)));
   Assert.Throws<FormatException>(()=>PresentationBinaryCodec.Decode(bytes,new PresentationBinaryLimits(maxStringBytes:2)));
   Assert.Throws<FormatException>(()=>PresentationBinaryCodec.Decode(bytes,new PresentationBinaryLimits(maxBytes:9)));
   var two=new LuaTable{{1L,true},{2L,false}};Assert.Throws<FormatException>(()=>PresentationBinaryCodec.Decode(PresentationBinaryCodec.Encode(two),new PresentationBinaryLimits(maxPairs:1)));
   Assert.Throws<FormatException>(()=>PresentationBinaryCodec.Encode(two,new PresentationBinaryLimits(maxPairs:1)));
   Assert.That(PresentationBinaryCodec.Encode(false,new PresentationBinaryLimits(maxBytes:9)).Length,Is.EqualTo(9),"Maximum-sized exact payload must permit rewriting its fixed header");
   var shared=new LuaTable{{1L,true}};var tree=new LuaTable{{"a",shared},{"b",shared}};Assert.That(PresentationBinaryCodec.DecodeTable(PresentationBinaryCodec.Encode(tree)).Count,Is.EqualTo(2));
  }
 }
}
