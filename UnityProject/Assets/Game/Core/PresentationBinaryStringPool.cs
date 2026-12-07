// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using System.Text;
namespace MerchantKnights.Core
{
 // Own one per presentation session. No global cache, input-buffer retention,
 // Unicode normalization, locale comparison or replacement UTF-8 decoding.
 public sealed class PresentationBinaryStringPool
 {
  sealed class Entry{public byte[] Bytes;public string Text;public Entry Next;}
  readonly Dictionary<ulong,Entry> entries;readonly int maxEntries,maxUtf8Bytes,maxStringBytes;int count,retainedBytes;
  public int Count=>count;public int RetainedUtf8Bytes=>retainedBytes;
  public long Hits{get;private set;}public long Misses{get;private set;}
  public PresentationBinaryStringPool(int maxEntries=8192,int maxUtf8Bytes=4*1024*1024,int maxStringBytes=2048)
  {
   if(maxEntries<1||maxEntries>65536||maxUtf8Bytes<1||maxUtf8Bytes>16*1024*1024||maxStringBytes<1||maxStringBytes>8*1024*1024)throw new ArgumentOutOfRangeException(nameof(maxEntries));
   this.maxEntries=maxEntries;this.maxUtf8Bytes=maxUtf8Bytes;this.maxStringBytes=maxStringBytes;entries=new Dictionary<ulong,Entry>(Math.Min(maxEntries,4096));
  }
  public void Clear(){entries.Clear();count=retainedBytes=0;Hits=Misses=0;}
  static ulong Hash(byte[] data,int start,int length)
  {
   // Sampled hash is a lookup accelerator, never an equality/UTF8 decision.
   // At most eight byte-exact comparisons per bucket bound collision work.
   ulong h=(ulong)(uint)length*11400714819323198485UL;
   if(length>=8){h^=BitConverter.ToUInt64(data,start);if(length>8)h^=BitConverter.ToUInt64(data,start+length-8)*14029467366897019727UL;if(length>16)h^=BitConverter.ToUInt64(data,start+length/2-4)*1609587929392839161UL;}
   else if(length>=4)h^=BitConverter.ToUInt32(data,start)|(ulong)BitConverter.ToUInt32(data,start+length-4)<<32;
   else for(int i=0;i<length;i++)h^=(ulong)data[start+i]<<(8*i);
   h^=h>>33;h*=14029467366897019727UL;return h^(h>>29);
  }
  internal string Read(byte[] data,int start,int length,UTF8Encoding utf8)
  {
   if(length>maxStringBytes){Misses++;return utf8.GetString(data,start,length);}
   ulong hash=Hash(data,start,length);entries.TryGetValue(hash,out var first);int bucket=0;
   for(var e=first;e!=null;e=e.Next)
   {
    bucket++;if(e.Bytes.Length!=length)continue;int i=0;
    while(i+8<=length&&BitConverter.ToUInt64(e.Bytes,i)==BitConverter.ToUInt64(data,start+i))i+=8;
    while(i<length&&e.Bytes[i]==data[start+i])i++;
    if(i==length){Hits++;return e.Text;}
   }
   // A cache hit is byte-identical to a string previously validated with the
   // strict decoder. Every miss, including a full/colliding pool, validates.
   string text=utf8.GetString(data,start,length);Misses++;
   if(bucket<8&&count<maxEntries&&length<=maxUtf8Bytes-retainedBytes)
   {
    var bytes=new byte[length];Buffer.BlockCopy(data,start,bytes,0,length);
    entries[hash]=new Entry{Bytes=bytes,Text=text,Next=first};count++;retainedBytes+=length;
   }
   return text;
  }
 }
}
