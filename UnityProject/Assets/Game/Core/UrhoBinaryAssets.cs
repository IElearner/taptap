// SPDX-License-Identifier: AGPL-3.0-only
// Parse the shipped format, retaining original vertices, draw ranges, skeleton and keyframes.
using System;
using System.Collections.Generic;
using System.IO;
using System.Text;

namespace MerchantKnights.Core
{
    public sealed class UrhoVertexBuffer
    {
        public int Count, Stride;
        public uint[] Elements;
        public byte[] Data;
        public int AttributeOffset(int semantic, int semanticIndex = 0)
        {
            int offset = 0;
            foreach (uint element in Elements)
            {
                if (((element >> 8) & 255) == semantic && (element >> 16) == semanticIndex) return offset;
                offset += UrhoBinaryAssets.ElementSize(element);
            }
            return -1;
        }
        public float[] FloatAttribute(int vertex, int semantic, int components, int semanticIndex = 0)
        {
            int offset = AttributeOffset(semantic, semanticIndex);
            if (vertex < 0 || vertex >= Count || offset < 0 || offset + components * 4 > Stride)
                throw new FormatException("Missing or invalid vertex attribute.");
            var values = new float[components];
            for (int i = 0; i < components; i++) values[i] = BitConverter.ToSingle(Data, vertex * Stride + offset + i * 4);
            return values;
        }
    }
    public sealed class UrhoDraw
    {
        public float Distance;
        public uint Primitive, VertexBuffer, IndexBuffer, FirstIndex, IndexCount;
    }
    public sealed class UrhoGeometry
    {
        public uint[] BoneMapping;
        public UrhoDraw[] Lods;
    }
    public sealed class UrhoBone
    {
        public string Name;
        public uint Parent;
        public float[] Position, RotationWxyz, Scale, InverseBind3x4;
        public byte CollisionMask;
        public float Radius;
        public float[] CollisionBounds;
    }
    public sealed class UrhoModel
    {
        public UrhoVertexBuffer[] Vertices;
        public uint[][] Indices;
        public UrhoGeometry[] Geometries;
        public UrhoBone[] Bones;
        public float[] Bounds;
        public byte[] RemainingMetadata;
    }
    public sealed class UrhoAnimationTrack
    {
        public string BoneName;
        public byte Channels;
        // Key layout: time, optional XYZ position, optional WXYZ rotation, optional XYZ scale.
        public float[][] Keys;
    }
    public sealed class UrhoAnimation
    {
        public string Name;
        public float Duration;
        public UrhoAnimationTrack[] Tracks;
    }

    public static class UrhoBinaryAssets
    {
        private static readonly int[] ElementSizes = { 4, 4, 8, 12, 16, 4, 4 };
        public static int ElementSize(uint element)
        {
            uint type = element & 255;
            if (type >= ElementSizes.Length) throw new NotSupportedException("Unknown Urho vertex element type " + type);
            return ElementSizes[type];
        }
        private sealed class Reader : IDisposable
        {
            private readonly MemoryStream stream;
            public readonly BinaryReader Binary;
            public Reader(byte[] bytes) { stream = new MemoryStream(bytes, false); Binary = new BinaryReader(stream, Encoding.UTF8); }
            public int Count(int limit = 1000000)
            {
                uint value = Binary.ReadUInt32();
                if (value > limit) throw new FormatException("Asset count exceeds supported bounds.");
                return (int)value;
            }
            public byte[] Bytes(int count)
            {
                byte[] value = Binary.ReadBytes(count);
                if (value.Length != count) throw new EndOfStreamException("Truncated binary asset.");
                return value;
            }
            public string Name()
            {
                var value = new List<byte>();
                for (int i = 0; i < 65536; i++)
                {
                    byte b = Binary.ReadByte();
                    if (b == 0) return new UTF8Encoding(false, true).GetString(value.ToArray());
                    value.Add(b);
                }
                throw new FormatException("Asset name exceeds limit.");
            }
            public float[] Floats(int count)
            {
                var value = new float[count];
                for (int i = 0; i < count; i++)
                {
                    value[i] = Binary.ReadSingle();
                    if (float.IsNaN(value[i]) || float.IsInfinity(value[i])) throw new FormatException("Nonfinite asset value.");
                }
                return value;
            }
            public byte[] Remaining() => Bytes(checked((int)(stream.Length - stream.Position)));
            public void Dispose() { Binary.Dispose(); stream.Dispose(); }
        }

        public static UrhoModel ReadModel(byte[] bytes)
        {
            using var r = new Reader(bytes);
            if (Encoding.ASCII.GetString(r.Bytes(4)) != "UMD2") throw new NotSupportedException("Expected UMD2; no guessed conversion is applied.");
            var result = new UrhoModel { Vertices = new UrhoVertexBuffer[r.Count(256)] };
            for (int i = 0; i < result.Vertices.Length; i++)
            {
                var v = new UrhoVertexBuffer { Count = r.Count(), Elements = new uint[r.Count(64)] };
                for (int j = 0; j < v.Elements.Length; j++) { v.Elements[j] = r.Binary.ReadUInt32(); v.Stride += ElementSize(v.Elements[j]); }
                r.Binary.ReadUInt32(); r.Binary.ReadUInt32(); // Morph range, retained source still authoritative.
                v.Data = r.Bytes(checked(v.Count * v.Stride)); result.Vertices[i] = v;
            }
            result.Indices = new uint[r.Count(256)][];
            for (int i = 0; i < result.Indices.Length; i++)
            {
                int count = r.Count(10000000); uint width = r.Binary.ReadUInt32();
                if (width != 2 && width != 4) throw new NotSupportedException("Unknown index width.");
                var indices = new uint[count];
                for (int j = 0; j < count; j++) indices[j] = width == 2 ? r.Binary.ReadUInt16() : r.Binary.ReadUInt32();
                result.Indices[i] = indices;
            }
            result.Geometries = new UrhoGeometry[r.Count(65536)];
            for (int i = 0; i < result.Geometries.Length; i++)
            {
                var geometry = new UrhoGeometry { BoneMapping = new uint[r.Count(65536)] };
                for (int j = 0; j < geometry.BoneMapping.Length; j++) geometry.BoneMapping[j] = r.Binary.ReadUInt32();
                geometry.Lods = new UrhoDraw[r.Count(256)];
                for (int j = 0; j < geometry.Lods.Length; j++)
                {
                    var draw = new UrhoDraw {
                        Distance = r.Floats(1)[0], Primitive = r.Binary.ReadUInt32(), VertexBuffer = r.Binary.ReadUInt32(),
                        IndexBuffer = r.Binary.ReadUInt32(), FirstIndex = r.Binary.ReadUInt32(), IndexCount = r.Binary.ReadUInt32()
                    };
                    if (draw.VertexBuffer >= result.Vertices.Length || draw.IndexBuffer >= result.Indices.Length
                        || (ulong)draw.FirstIndex + draw.IndexCount > (ulong)result.Indices[draw.IndexBuffer].Length)
                        throw new FormatException("Draw range exceeds its buffer.");
                    geometry.Lods[j] = draw;
                }
                result.Geometries[i] = geometry;
            }
            if (r.Count() != 0) throw new NotSupportedException("Morph targets require explicit conversion; refusing to drop them.");
            result.Bones = new UrhoBone[r.Count(65536)];
            for (int i = 0; i < result.Bones.Length; i++)
            {
                var bone = new UrhoBone { Name = r.Name(), Parent = r.Binary.ReadUInt32(), Position = r.Floats(3),
                    RotationWxyz = r.Floats(4), Scale = r.Floats(3), InverseBind3x4 = r.Floats(12), CollisionMask = r.Binary.ReadByte() };
                if ((bone.CollisionMask & 1) != 0) bone.Radius = r.Floats(1)[0];
                if ((bone.CollisionMask & 2) != 0) bone.CollisionBounds = r.Floats(6);
                result.Bones[i] = bone;
            }
            result.Bounds = r.Floats(6);
            result.RemainingMetadata = r.Remaining();
            return result;
        }

        public static UrhoAnimation ReadAnimation(byte[] bytes)
        {
            using var r = new Reader(bytes);
            if (Encoding.ASCII.GetString(r.Bytes(4)) != "UANI") throw new NotSupportedException("Expected UANI.");
            var result = new UrhoAnimation { Name = r.Name(), Duration = r.Floats(1)[0], Tracks = new UrhoAnimationTrack[r.Count(65536)] };
            if (result.Duration < 0) throw new FormatException("Negative animation duration.");
            for (int i = 0; i < result.Tracks.Length; i++)
            {
                var track = new UrhoAnimationTrack { BoneName = r.Name(), Channels = r.Binary.ReadByte(), Keys = new float[r.Count()][] };
                if ((track.Channels & ~7) != 0) throw new NotSupportedException("Unknown animation channel.");
                int columns = 1 + ((track.Channels & 1) != 0 ? 3 : 0) + ((track.Channels & 2) != 0 ? 4 : 0) + ((track.Channels & 4) != 0 ? 3 : 0);
                for (int j = 0; j < track.Keys.Length; j++)
                {
                    track.Keys[j] = r.Floats(columns);
                    if (j > 0 && track.Keys[j][0] < track.Keys[j - 1][0]) throw new FormatException("Animation time is not ordered.");
                }
                result.Tracks[i] = track;
            }
            if (r.Remaining().Length != 0) throw new FormatException("Unexpected animation tail; investigate source version.");
            return result;
        }
    }
}
