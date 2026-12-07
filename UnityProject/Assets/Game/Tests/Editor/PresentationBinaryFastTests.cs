// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Linq;
using System.Text;
using MerchantKnights.Core;
using NUnit.Framework;
namespace MerchantKnights.Tests
{
 public sealed class PresentationBinaryFastTests
 {
  [Test]public void PoolRequiresExactValidUtf8IncludingCollisionsAndMutableInput()
  {
   var pool=new PresentationBinaryStringPool();string source=new string('a',40);byte[] wire=PresentationBinaryCodec.Encode(source);
   string a=(string)PresentationBinaryCodec.Decode(wire,stringPool:pool);string b=(string)PresentationBinaryCodec.Decode((byte[])wire.Clone(),stringPool:pool);Assert.That(ReferenceEquals(a,b),Is.True);
   // Byte 12 is outside the sampled hash positions. Equal hash cannot make
   // invalid UTF8 a hit; validation/equality must inspect the actual bytes.
   wire[13+12]=255;Assert.Throws<FormatException>(()=>PresentationBinaryCodec.Decode(wire,stringPool:pool));Assert.That(pool.Count,Is.EqualTo(1));
   wire[13+12]=(byte)'b';Assert.That((string)PresentationBinaryCodec.Decode(wire,stringPool:pool),Is.Not.EqualTo(source));
   wire[13+12]=(byte)'a';Assert.That(ReferenceEquals(a,PresentationBinaryCodec.Decode(wire,stringPool:pool)),Is.True,"Pool must copy bytes instead of retaining the mutable input buffer");
   foreach(var bytes in new[]{new byte[]{0xC0,0xAF},new byte[]{0xED,0xA0,0x80},new byte[]{0xF4,0x90,0x80,0x80},new byte[]{0xE2,0x82}})
   {var bad=new byte[13+bytes.Length];Encoding.ASCII.GetBytes("MKP1").CopyTo(bad,0);BitConverter.GetBytes((uint)(bad.Length-8)).CopyTo(bad,4);bad[8]=5;BitConverter.GetBytes((uint)bytes.Length).CopyTo(bad,9);bytes.CopyTo(bad,13);Assert.Throws<FormatException>(()=>PresentationBinaryCodec.Decode(bad,stringPool:pool));}
  }
  [Test]public void PoolHasStrictMemoryBoundsAndPreservesDistinctUnicodeKeys()
  {
   var pool=new PresentationBinaryStringPool(2,8,4);for(int i=0;i<1000;i++)PresentationBinaryCodec.Decode(PresentationBinaryCodec.Encode("a"+i),stringPool:pool);
   Assert.That(pool.Count,Is.LessThanOrEqualTo(2));Assert.That(pool.RetainedUtf8Bytes,Is.LessThanOrEqualTo(8));
   var keys=new LuaTable{{"é",long.MinValue},{"e\u0301",long.MaxValue},{"nul\0😀",-0d}};var wire=PresentationBinaryCodec.Encode(keys);
   Assert.That(ExactSaveCodec.Exact(keys,PresentationBinaryCodec.Decode(wire,stringPool:pool)),Is.True);pool.Clear();Assert.That(pool.Count,Is.Zero);Assert.That(pool.RetainedUtf8Bytes,Is.Zero);
   Assert.Throws<FormatException>(()=>PresentationBinaryCodec.Decode(wire,new PresentationBinaryLimits(maxStringBytes:1),pool));
  }
  [Test]public void PreallocationReservesAncestorPairsAndKeepsAllDuplicateKeyGuards()
  {
   byte[] pair=PresentationBinaryCodec.Encode(new LuaTable{{"k",true}});byte[] duplicate=new byte[8+5+2*(pair.Length-13)];Array.Copy(pair,duplicate,13);duplicate[9]=2;
   Array.Copy(pair,13,duplicate,13,pair.Length-13);Array.Copy(pair,13,duplicate,pair.Length,pair.Length-13);BitConverter.GetBytes((uint)(duplicate.Length-8)).CopyTo(duplicate,4);
   var pool=new PresentationBinaryStringPool();Assert.Throws<FormatException>(()=>PresentationBinaryCodec.Decode(duplicate,stringPool:pool));duplicate[duplicate.Length-1]=0;Assert.Throws<FormatException>(()=>PresentationBinaryCodec.Decode(duplicate,stringPool:pool));duplicate[pair.Length-1]=0;Assert.Throws<FormatException>(()=>PresentationBinaryCodec.Decode(duplicate,stringPool:pool));
   // Each of two nested headers claims 1000 pairs. Reserve the root's future
   // 2000 nodes before allocating the child: the total limit is only 2001.
   var bad=new byte[7000];Encoding.ASCII.GetBytes("MKP1").CopyTo(bad,0);BitConverter.GetBytes((uint)(bad.Length-8)).CopyTo(bad,4);bad[8]=6;BitConverter.GetBytes(1000u).CopyTo(bad,9);bad[13]=3;bad[22]=6;BitConverter.GetBytes(1000u).CopyTo(bad,23);
   var error=Assert.Throws<FormatException>(()=>PresentationBinaryCodec.Decode(bad,new PresentationBinaryLimits(maxNodes:2001),pool));Assert.That(error.Message,Does.Contain("table size"));
  }
 }
}
