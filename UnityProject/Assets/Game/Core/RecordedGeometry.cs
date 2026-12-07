// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.IO;
using System.Text;

namespace MerchantKnights.Core
{
    public sealed class RecordedGeometryGroup { public string MaterialJson; public int Count; public float[] Vertices; }
    public sealed class RecordedGeometryChunk { public string Name; public bool Enabled=true,CastShadows;public RecordedGeometryGroup[] Groups; }
    public static class RecordedGeometry
    {
        public static RecordedGeometryChunk[] Decode(byte[] bytes)
        {
            using var stream=new MemoryStream(bytes,false);using var reader=new BinaryReader(stream,Encoding.UTF8);
            string version=Encoding.ASCII.GetString(reader.ReadBytes(4));
            if(version!="MKG1"&&version!="MKG2")throw new FormatException("Invalid recorded geometry version.");
            int Count(int maximum){uint n=reader.ReadUInt32();if(n>maximum)throw new FormatException("Recorded geometry count exceeds limit.");return(int)n;}
            string Text(){int count=Count(1024*1024);byte[] data=reader.ReadBytes(count);if(data.Length!=count)throw new EndOfStreamException();return new UTF8Encoding(false,true).GetString(data);}
            var chunks=new RecordedGeometryChunk[Count(65536)];
            for(int i=0;i<chunks.Length;i++)
            {
                string name=Text();uint flags=version=="MKG2"?reader.ReadUInt32():1;
                var chunk=new RecordedGeometryChunk{Name=name,Enabled=(flags&1)!=0,CastShadows=(flags&2)!=0,Groups=new RecordedGeometryGroup[Count(64)]};chunks[i]=chunk;
                for(int g=0;g<chunk.Groups.Length;g++)
                {
                    string material=Text();int count=Count(16_000_000);
                    if(count%3!=0)throw new FormatException("Recorded draw is not a triangle list.");
                    long size=(long)count*64;if(size>stream.Length-stream.Position)throw new EndOfStreamException();
                    var values=new float[checked(count*16)];
                    for(int j=0;j<values.Length;j++){values[j]=reader.ReadSingle();if(float.IsNaN(values[j])||float.IsInfinity(values[j]))throw new FormatException("Nonfinite vertex.");}
                    chunk.Groups[g]=new RecordedGeometryGroup{MaterialJson=material,Count=count,Vertices=values};
                }
            }
            if(stream.Position!=stream.Length)throw new FormatException("Trailing recorded geometry bytes.");
            return chunks;
        }
    }
}
