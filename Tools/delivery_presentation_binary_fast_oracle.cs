// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using MerchantKnights.Core;
using MerchantKnights.Tests;
using Newtonsoft.Json;
public static class PresentationFastOracle
{
 static long Allocated(){var method=typeof(GC).GetMethod("GetAllocatedBytesForCurrentThread");return method==null?0:((Func<long>)Delegate.CreateDelegate(typeof(Func<long>),method))();}
 static object Bench(byte[] bytes,int count,bool pooled)
 {
#if FAST
  var pool=pooled?new PresentationBinaryStringPool():null;
  Func<object> decode=()=>PresentationBinaryCodec.Decode(bytes,stringPool:pool);
#else
  Func<object> decode=()=>PresentationBinaryCodec.Decode(bytes);
#endif
  for(int i=0;i<8;i++)decode();GC.Collect();GC.WaitForPendingFinalizers();GC.Collect();long allocated=Allocated();var times=new List<double>();int gc0=GC.CollectionCount(0),gc1=GC.CollectionCount(1);
  for(int i=0;i<count;i++){long start=Stopwatch.GetTimestamp();decode();times.Add((Stopwatch.GetTimestamp()-start)*1000d/Stopwatch.Frequency);}
  allocated=Allocated()-allocated;times.Sort();
#if FAST
  return new{mean=times.Average(),median=times[times.Count/2],p95=times[(int)(times.Count*.95)],allocatedBytesPerDecode=allocated/(double)count,gen0=GC.CollectionCount(0)-gc0,gen1=GC.CollectionCount(1)-gc1,poolEntries=pool?.Count??0,poolUtf8Bytes=pool?.RetainedUtf8Bytes??0,poolHits=pool?.Hits??0,poolMisses=pool?.Misses??0};
#else
  return new{mean=times.Average(),median=times[times.Count/2],p95=times[(int)(times.Count*.95)],allocatedBytesPerDecode=allocated/(double)count,gen0=GC.CollectionCount(0)-gc0,gen1=GC.CollectionCount(1)-gc1};
#endif
 }
 public static int Main(string[] args)
 {
  try
  {
   if(args[0]=="--baseline-wire-to-exact")
   {File.WriteAllText(args[2],ExactSaveCodec.Encode(PresentationBinaryCodec.Decode(File.ReadAllBytes(args[1]))));return 0;}
   var tests=new PresentationBinaryCodecTests();tests.TypedValuesRetainEveryInt64DoubleBitAndUtf8KeyOrdering();tests.InvalidWireCannotAllocateUnboundedTablesOrAcceptBadTypes();tests.EveryComplexityGateIsEnforcedAndNilPairsCannotHideDuplicates();
#if FAST
   var extra=new PresentationBinaryFastTests();extra.PoolRequiresExactValidUtf8IncludingCollisionsAndMutableInput();extra.PoolHasStrictMemoryBoundsAndPreservesDistinctUnicodeKeys();extra.PreallocationReservesAncestorPairsAndKeepsAllDuplicateKeyGuards();
#endif
   var rows=new List<object>();foreach(string path in Directory.GetFiles(args[0],"*.bin").OrderBy(x=>x,StringComparer.Ordinal))
   {
    string name=Path.GetFileNameWithoutExtension(path);byte[] bytes=File.ReadAllBytes(path);var expected=ExactSaveCodec.Decode(File.ReadAllText(Path.ChangeExtension(path,".exact2.json"))).Data;
    var decoded=PresentationBinaryCodec.Decode(bytes);if(!ExactSaveCodec.Exact(decoded,expected)||!PresentationBinaryCodec.Encode(decoded).SequenceEqual(bytes))throw new Exception("All-field/bit/order mismatch "+name);
#if FAST
    var pool=new PresentationBinaryStringPool();for(int i=0;i<3;i++){var pooled=PresentationBinaryCodec.Decode(bytes,stringPool:pool);if(!ExactSaveCodec.Exact(pooled,expected)||!PresentationBinaryCodec.Encode(pooled).SequenceEqual(bytes))throw new Exception("Pooled data differs "+name);}
#endif
    if(bytes.Length<100000){rows.Add(new{name,bytes=bytes.Length,bitExact=true});continue;}
    var plain=Bench(bytes,80,false);
#if FAST
    var cached=Bench(bytes,80,true);rows.Add(new{name,bytes=bytes.Length,bitExact=true,plain,cached});
#else
    rows.Add(new{name,bytes=bytes.Length,bitExact=true,plain});
#endif
   }
   File.WriteAllText(args[1],JsonConvert.SerializeObject(new{passed=true,cases=rows,scope="Standalone pinned Mono CPU codec, not Player FPS; pooled and nonpooled canonical wire compared to original exact JSON"},Formatting.Indented));Console.WriteLine("PRESENTATION_FAST_ORACLE_PASS files="+rows.Count);return 0;
  }catch(Exception e){Console.Error.WriteLine(e);return 1;}
 }
}
