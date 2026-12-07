// SPDX-License-Identifier: AGPL-3.0-only
#if UNITY_EDITOR
using System;
using System.IO;
using UnityEditor;
using UnityEngine;
using UnityEngine.Experimental.Rendering;
namespace MerchantKnights.Editor
{
    public static class PrepareLegacyVisualIbl
    {
        public static void Run()
        {
            const string destination="Assets/Game/Imported/Resources/VisualEnvironment/DaySpecularHDR.asset";
            if(AssetDatabase.LoadAssetAtPath<Cubemap>(destination))return;
            bool astc=SystemInfo.SupportsTextureFormat(TextureFormat.ASTC_6x6);
            string source=Path.GetFullPath(Path.Combine(Application.dataPath,"../../.local-evidence/visual-ibl-staging/OriginalDaySpecular."+(astc?"default":"windows")+".ktx.bytes"));
            var cube=Import(source,destination);Debug.Log("ORIGINAL_IBL_IMPORTED "+cube.name+" format="+cube.graphicsFormat);
        }
        // Explicit opt-in: source licensing and native runtime platform behaviour
        // remain separate from faithful container import. No RenderSettings change.
        public static Cubemap Import(string sourcePath,string destinationPath)
        {
            byte[] data=File.ReadAllBytes(sourcePath);
            byte[] magic={0xab,0x4b,0x54,0x58,0x20,0x31,0x31,0xbb,0x0d,0x0a,0x1a,0x0a};
            if(data.Length<64)throw new InvalidDataException("Truncated original KTX");
            for(int i=0;i<12;i++)if(data[i]!=magic[i])throw new InvalidDataException("Original image is KTX1, despite its .dds name");
            using(var reader=new BinaryReader(new MemoryStream(data)))
            {
                reader.BaseStream.Position=12;uint endian=reader.ReadUInt32(),type=reader.ReadUInt32(),typeSize=reader.ReadUInt32(),format=reader.ReadUInt32(),internalFormat=reader.ReadUInt32();reader.ReadUInt32();
                int width=reader.ReadInt32(),height=reader.ReadInt32(),depth=reader.ReadInt32(),arrays=reader.ReadInt32(),faces=reader.ReadInt32(),mips=reader.ReadInt32(),metadata=reader.ReadInt32();
                bool astc=internalFormat==0x93b4,bc7=internalFormat==0x8e8e;
                if(endian!=0x04030201||type!=0||typeSize!=1||format!=0||(!astc&&!bc7)||width!=64||height!=64||depth!=1||arrays!=1||faces!=6||mips!=7||metadata!=141)
                    throw new InvalidDataException("Unexpected original DaySpecular KTX layout");
                var textureFormat=astc?TextureFormat.ASTC_6x6:TextureFormat.BC7;
                if(!SystemInfo.SupportsTextureFormat(textureFormat))throw new NotSupportedException("Original platform compressed cubemap unsupported: "+textureFormat);
                var graphicsFormat=astc?GraphicsFormat.RGBA_ASTC6X6_UNorm:GraphicsFormat.RGBA_BC7_UNorm;
                var cube=new Cubemap(width,graphicsFormat,TextureCreationFlags.MipChain);
                try
                {
                    reader.BaseStream.Position=64+metadata;
                    for(int mip=0;mip<mips;mip++)
                    {
                        int size=reader.ReadInt32(),block=astc?6:4,extent=Math.Max(1,width>>mip),blocks=(extent+block-1)/block,faceBytes=blocks*blocks*16;
                        if(size!=faceBytes*6||reader.BaseStream.Position+size>data.Length)throw new InvalidDataException("Bad original combined-face mip length");
                        for(int face=0;face<6;face++){cube.SetPixelData<byte>(data,mip,(CubemapFace)face,checked((int)reader.BaseStream.Position));reader.BaseStream.Position+=faceBytes;}
                    }
                    if(reader.BaseStream.Position!=data.Length)throw new InvalidDataException("Unexpected KTX trailing bytes");
                    cube.name="OriginalDaySpecular_"+(astc?"default_ASTC6x6":"windows_BC7");cube.wrapMode=TextureWrapMode.Clamp;cube.filterMode=FilterMode.Trilinear;cube.Apply(false,false);
                    if(AssetDatabase.LoadMainAssetAtPath(destinationPath)!=null)throw new IOException("Refusing to overwrite existing cubemap asset");
                    Directory.CreateDirectory(Path.GetDirectoryName(destinationPath));AssetDatabase.CreateAsset(cube,destinationPath);AssetDatabase.SaveAssets();return cube;
                }
                catch { if(cube!=null&&!AssetDatabase.Contains(cube))UnityEngine.Object.DestroyImmediate(cube);throw; }
            }
        }
    }
}
#endif
