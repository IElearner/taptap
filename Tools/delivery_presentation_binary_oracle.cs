// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.IO;
using System.Linq;
using System.Diagnostics;
using System.Collections.Generic;
using MerchantKnights.Core;
using MerchantKnights.Tests;
using Newtonsoft.Json;
public static class PresentationBinaryOracle
{
 public static int Main(string[] args)
 {
  try
  {
   var tests=new PresentationBinaryCodecTests();tests.TypedValuesRetainEveryInt64DoubleBitAndUtf8KeyOrdering();tests.InvalidWireCannotAllocateUnboundedTablesOrAcceptBadTypes();tests.EveryComplexityGateIsEnforcedAndNilPairsCannotHideDuplicates();
   var folder=args[0];
   using(var vm=new NativeLuaState())
   {
    string module=File.ReadAllText(args[1]);var wire=vm.ExecuteBytes("local B=(function()\n"+module+"\nend)(); return B.Encode({n=-0.0,lo=math.mininteger,hi=math.maxinteger,text='a\\0中文😀',[1]='i123'})");
    var table=PresentationBinaryCodec.DecodeTable(wire);if(BitConverter.DoubleToInt64Bits((double)table["n"])!=long.MinValue||(long)table["lo"]!=long.MinValue||(long)table["hi"]!=long.MaxValue||(string)table["text"]!="a\0中文😀")throw new Exception("Length-based native ABI changed binary data");
   }
   var rows=new List<object>();var files=Directory.GetFiles(folder,"*.bin").OrderBy(x=>x,StringComparer.Ordinal).ToArray();
   foreach(var path in files)
   {
    string name=Path.GetFileNameWithoutExtension(path);var bytes=File.ReadAllBytes(path);string json=File.ReadAllText(Path.Combine(folder,name+".exact2.json"));
    var exact=ExactSaveCodec.Decode(json).Data;var binary=PresentationBinaryCodec.Decode(bytes);
    if(ExactSaveCodec.Encode(exact)!=ExactSaveCodec.Encode(binary))throw new Exception("Original ExactCodec data differs: "+name);
    var encoded=PresentationBinaryCodec.Encode(binary);if(!encoded.SequenceEqual(bytes))throw new Exception("C#/Lua wire order or bits differ: "+name);
    for(int i=0;i<3;i++){ExactSaveCodec.Decode(json);PresentationBinaryCodec.Decode(bytes);}
    int n=20;var sw=Stopwatch.StartNew();for(int i=0;i<n;i++)ExactSaveCodec.Decode(json);sw.Stop();double old=sw.Elapsed.TotalMilliseconds/n;sw.Restart();for(int i=0;i<n;i++)PresentationBinaryCodec.Decode(bytes);sw.Stop();
    rows.Add(new{name,jsonBytes=System.Text.Encoding.UTF8.GetByteCount(json),binaryBytes=bytes.Length,csharpExactDecodeMilliseconds=old,csharpBinaryDecodeMilliseconds=sw.Elapsed.TotalMilliseconds/n,originalExactDataEqual=true,LuaAndCSharpWireByteEqual=true});
   }
   File.WriteAllText(Path.Combine(folder,"csharp-results.json"),JsonConvert.SerializeObject(new{passed=true,typedValueAndBoundsTests=3,nativeLengthBasedAbiVerified=true,cases=rows,scope="Standalone bundled Mono, not Unity/Player FPS; JSON used only as comparison oracle"},Formatting.Indented));Console.WriteLine("PRESENTATION_BINARY_ORACLE_PASS files="+files.Length);return 0;
  }
  catch(Exception e){Console.Error.WriteLine(e);return 1;}
 }
}
