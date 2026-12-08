// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using System.IO;
using System.Text;
namespace MerchantKnights.Core
{
 public sealed class PresentationBinaryLimits
 {
  public readonly int MaxBytes,MaxDepth,MaxNodes,MaxStringBytes,MaxPairs;
  public static readonly PresentationBinaryLimits Default=new PresentationBinaryLimits();
  public PresentationBinaryLimits(int maxBytes=64*1024*1024,int maxDepth=100,int maxNodes=4*1024*1024,int maxStringBytes=8*1024*1024,int maxPairs=1024*1024)
  {
   if(maxBytes<9||maxBytes>64*1024*1024||maxDepth<1||maxDepth>100||maxNodes<1||maxNodes>4*1024*1024||maxStringBytes<1||maxStringBytes>8*1024*1024||maxPairs<1||maxPairs>1024*1024)throw new ArgumentOutOfRangeException(nameof(maxBytes),"Invalid presentation binary limits");
   MaxBytes=maxBytes;MaxDepth=maxDepth;MaxNodes=maxNodes;MaxStringBytes=maxStringBytes;MaxPairs=maxPairs;
  }
 }
 // No Newtonsoft/JToken/Unity dependency. Binary strings cross native ABI by length.
 public static class PresentationBinaryCodec
 {
  private static readonly UTF8Encoding Utf8=new UTF8Encoding(false,true);
  private static readonly object False=false,True=true;
  // Reuse immutable boxes for frequent wire values and vector keys. Signed
  // zero and the original Int64/Double distinction survive decoding.
  private const int FirstCachedInteger=-16;
  private const int LastCachedInteger=1024;
  private static readonly object[] Integers=BoxIntegers();
  private static readonly object PositiveZero=0d, NegativeZero=BitConverter.Int64BitsToDouble(long.MinValue), One=1d;
  private static object[] BoxIntegers()
  {
   var result=new object[LastCachedInteger-FirstCachedInteger+1];
   for(int value=FirstCachedInteger;value<=LastCachedInteger;value++)result[value-FirstCachedInteger]=(long)value;
   return result;
  }
  private static object BoxInteger(long value)=>value>=FirstCachedInteger&&value<=LastCachedInteger?Integers[(int)value-FirstCachedInteger]:(object)value;
  public static object Decode(byte[] bytes,PresentationBinaryLimits limits=null,PresentationBinaryStringPool stringPool=null)
  {
   var reader=new Reader(bytes,limits??PresentationBinaryLimits.Default,stringPool);return reader.Decode();
  }
  public static LuaTable DecodeTable(byte[] bytes,PresentationBinaryLimits limits=null,PresentationBinaryStringPool stringPool=null)=>Decode(bytes,limits,stringPool)as LuaTable??throw new FormatException("Presentation root is not a table");
  private sealed class Reader
  {
   readonly byte[] data;readonly PresentationBinaryLimits limits;readonly PresentationBinaryStringPool strings;int at,nodes,pending;
   public Reader(byte[] bytes,PresentationBinaryLimits bounds,PresentationBinaryStringPool pool){data=bytes;limits=bounds;strings=pool;}
   void Need(int n){if(n<0||data==null||n>data.Length-at)throw new FormatException("Truncated presentation binary payload");}
   byte U8(){Need(1);return data[at++];}
   uint U32(){Need(4);uint n=(uint)data[at]|(uint)data[at+1]<<8|(uint)data[at+2]<<16|(uint)data[at+3]<<24;at+=4;return n;}
   ulong U64(){Need(8);ulong n;if(BitConverter.IsLittleEndian)n=unchecked((ulong)BitConverter.ToInt64(data,at));else{n=0;for(int i=0;i<8;i++)n|=(ulong)data[at+i]<<(i*8);}at+=8;return n;}
   public object Decode()
   {
    if(data==null||data.Length<9||data.Length>limits.MaxBytes)throw new FormatException("Invalid presentation binary size");
    if(U8()!=77||U8()!=75||U8()!=80||U8()!=49)throw new FormatException("Incompatible presentation binary format");
    if(U32()!=(uint)(data.Length-8))throw new FormatException("Presentation binary length differs");
    object value=Read(0);if(at!=data.Length)throw new FormatException("Trailing presentation binary content");return value;
   }
   object Read(int depth)
   {
    if(depth>=limits.MaxDepth||++nodes>limits.MaxNodes)throw new FormatException("Presentation binary complexity limit");
    byte tag=U8();switch(tag)
    {
     case 0:return null;case 1:return False;case 2:return True;case 3:return BoxInteger(unchecked((long)U64()));
     case 4:
      long bits=unchecked((long)U64());
      if(bits==0)return PositiveZero;
      if(bits==long.MinValue)return NegativeZero;
      if(bits==0x3ff0000000000000L)return One;
      double value=BitConverter.Int64BitsToDouble(bits);if(double.IsNaN(value)||double.IsInfinity(value))throw new FormatException("Nonfinite presentation number");return value;
     case 5:
      uint size=U32();if(size>limits.MaxStringBytes||size>(uint)(data.Length-at))throw new FormatException("Invalid presentation string size");
      try{string text=strings==null?Utf8.GetString(data,at,(int)size):strings.Read(data,at,(int)size,Utf8);at+=(int)size;return text;}catch(DecoderFallbackException e){throw new FormatException("Invalid presentation UTF-8",e);}
     case 6:
      uint count=U32();if(count>limits.MaxPairs||count>(uint)((data.Length-at)/6)||count>(uint)((limits.MaxNodes-nodes-pending)/2))throw new FormatException("Invalid presentation table size");
      // Reserve the pending key/value nodes of all ancestors before capacity
      // allocation, so nested malformed count headers cannot multiply memory.
      pending+=checked((int)count*2);var table=new LuaTable((int)count);HashSet<object> nilKeys=null;
      for(uint i=0;i<count;i++)
      {
       // Encoder emits only canonical Int64/string keys; integral double keys
       // are valid Lua inputs but are normalized by Lua before serialization.
       Need(1);if(data[at]!=3&&data[at]!=5)throw new FormatException("Invalid presentation table key tag");
       pending--;object key=Read(depth+1);if(nilKeys!=null&&nilKeys.Contains(key))throw new FormatException("Duplicate presentation table key");
       pending--;object item=Read(depth+1);
       if(item!=null){try{table.Add(key,item);}catch(ArgumentException e){throw new FormatException("Duplicate presentation table key",e);}}
       else{if(table.ContainsKey(key))throw new FormatException("Duplicate presentation table key");if(nilKeys==null)nilKeys=new HashSet<object>();if(!nilKeys.Add(key))throw new FormatException("Duplicate presentation table key");}
      }
      return table;
     default:throw new FormatException("Unknown presentation binary tag");
    }
   }
  }
  public static byte[] Encode(object value,PresentationBinaryLimits limits=null)
  {
   using var writer=new Writer(limits??PresentationBinaryLimits.Default);return writer.Encode(value);
  }
  private sealed class Writer:IDisposable
  {
   readonly PresentationBinaryLimits limits;readonly MemoryStream stream=new MemoryStream();readonly HashSet<LuaTable> active=new HashSet<LuaTable>();int nodes;
   public Writer(PresentationBinaryLimits bounds){limits=bounds;}
   void Need(int n){if(n<0||stream.Length+n>limits.MaxBytes)throw new FormatException("Presentation binary size limit");}
   void U8(byte n){Need(1);stream.WriteByte(n);}
   void U32(uint n){Need(4);for(int i=0;i<4;i++)stream.WriteByte((byte)(n>>(i*8)));}
   void U64(ulong n){Need(8);for(int i=0;i<8;i++)stream.WriteByte((byte)(n>>(i*8)));}
   public byte[] Encode(object value)
   {
    U8(77);U8(75);U8(80);U8(49);U32(0);Write(value,0);long end=stream.Length;stream.Position=4;uint size=checked((uint)(end-8));for(int i=0;i<4;i++)stream.WriteByte((byte)(size>>(i*8)));return stream.ToArray();
   }
   void Write(object value,int depth)
   {
    if(depth>=limits.MaxDepth||++nodes>limits.MaxNodes)throw new FormatException("Presentation binary complexity limit");
    if(value==null){U8(0);return;}if(value is bool flag){U8(flag?(byte)2:(byte)1);return;}
    if(value is long integer){U8(3);U64(unchecked((ulong)integer));return;}
    if(value is double number){if(double.IsNaN(number)||double.IsInfinity(number))throw new FormatException("Nonfinite presentation number");U8(4);U64(unchecked((ulong)BitConverter.DoubleToInt64Bits(number)));return;}
    if(value is string text)
    {
     int size;try{size=Utf8.GetByteCount(text);}catch(EncoderFallbackException e){throw new FormatException("Invalid presentation UTF-16 input",e);}
     if(size>limits.MaxStringBytes)throw new FormatException("Presentation string size limit");Need(5+size);var bytes=Utf8.GetBytes(text);U8(5);U32((uint)size);stream.Write(bytes,0,bytes.Length);return;
    }
    if(!(value is LuaTable table))throw new FormatException("Unsupported presentation value type");
    if(!active.Add(table))throw new FormatException("Cyclic presentation table");
    var keys=new List<object>();foreach(var pair in table){if(!(pair.Key is string)&&!(pair.Key is long))throw new FormatException("Noncanonical presentation table key");if(pair.Value!=null)keys.Add(pair.Key);}
    if(keys.Count>limits.MaxPairs)throw new FormatException("Presentation table pair limit");keys.Sort(LuaTable.CompareKeys);U8(6);U32((uint)keys.Count);
    foreach(var key in keys){Write(key,depth+1);Write(table[key],depth+1);}active.Remove(table);
   }
   public void Dispose()=>stream.Dispose();
  }
 }
}
