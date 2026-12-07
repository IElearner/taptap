// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Security.Cryptography;
using MerchantKnights.Core;
using MerchantKnights.Runtime;
using UnityEditor.AssetImporters;
using UnityEngine;
using UnityEngine.Rendering;

namespace MerchantKnights.Editor
{
    internal static class AssetDigest
    {
        public static string Sha(byte[] bytes)
        {
            using var sha = SHA256.Create();
            return BitConverter.ToString(sha.ComputeHash(bytes)).Replace("-", "").ToLowerInvariant();
        }
    }

    [ScriptedImporter(1, "ani")]
    public sealed class UrhoAnimationImporter : ScriptedImporter
    {
        public override void OnImportAsset(AssetImportContext context)
        {
            byte[] bytes = File.ReadAllBytes(context.assetPath);
            var source = UrhoBinaryAssets.ReadAnimation(bytes);
            var result = ScriptableObject.CreateInstance<UrhoAnimationAsset>();
            result.SourceSha256 = AssetDigest.Sha(bytes); result.OriginalName = source.Name; result.Duration = source.Duration;
            result.Tracks = source.Tracks.Select(track => new UrhoAnimationKeys {
                BoneName = track.BoneName, Channels = track.Channels,
                Columns = 1 + ((track.Channels & 1) != 0 ? 3 : 0) + ((track.Channels & 2) != 0 ? 4 : 0) + ((track.Channels & 4) != 0 ? 3 : 0),
                Keys = track.Keys.SelectMany(x => x).ToArray()
            }).ToArray();
            context.AddObjectToAsset("original-keys", result); context.SetMainObject(result);
        }
    }

    [ScriptedImporter(2, "mdl")]
    public sealed class UrhoModelImporter : ScriptedImporter
    {
        // Urho textures use top-left UVs; Unity PNG sampling uses bottom-left UVs.
        public bool FlipTextureV = true;
        private static Vector3 V(float[] a) => new Vector3(a[0], a[1], a[2]);
        private static Quaternion Q(float[] a) => new Quaternion(a[1], a[2], a[3], a[0]);
        public override void OnImportAsset(AssetImportContext context)
        {
            byte[] bytes = File.ReadAllBytes(context.assetPath);
            var source = UrhoBinaryAssets.ReadModel(bytes);
            var root = new GameObject(Path.GetFileNameWithoutExtension(context.assetPath));
            var provenance = root.AddComponent<UrhoImportedModel>();
            provenance.SourceSha256 = AssetDigest.Sha(bytes); provenance.TextureVFlipped = FlipTextureV;
            var bones = new Transform[source.Bones.Length];
            for (int i = 0; i < bones.Length; i++) bones[i] = new GameObject(source.Bones[i].Name).transform;
            for (int i = 0; i < bones.Length; i++)
            {
                var bone = source.Bones[i];
                bones[i].SetParent(bone.Parent == i || bone.Parent >= bones.Length ? root.transform : bones[bone.Parent], false);
                bones[i].localPosition = V(bone.Position); bones[i].localRotation = Q(bone.RotationWxyz); bones[i].localScale = V(bone.Scale);
            }
            provenance.Bones = bones;
            var renderers = new List<Renderer>(); var distances = new List<float>();
            for (int geometryIndex = 0; geometryIndex < source.Geometries.Length; geometryIndex++)
            {
                var geometry = source.Geometries[geometryIndex];
                for (int lod = 0; lod < geometry.Lods.Length; lod++)
                {
                    var draw = geometry.Lods[lod];
                    if (draw.Primitive != 0 || draw.IndexCount % 3 != 0) throw new NotSupportedException("Only original triangle-list draws are currently mapped.");
                    var buffer = source.Vertices[draw.VertexBuffer];
                    var mesh = new Mesh { name = "Geometry" + geometryIndex + "_LOD" + lod,
                        indexFormat = buffer.Count > 65535 ? IndexFormat.UInt32 : IndexFormat.UInt16 };
                    var positions = new Vector3[buffer.Count];
                    var normals = buffer.AttributeOffset(1) >= 0 ? new Vector3[buffer.Count] : null;
                    var uv = buffer.AttributeOffset(4) >= 0 ? new Vector2[buffer.Count] : null;
                    // The shipped UrhoX exporter writes AO coordinates as semantic 8.
                    // Its native Metal vertex input reads this field as a_texcoord1.
                    int aoSemantic = buffer.AttributeOffset(8) >= 0 ? 8 : 4;
                    int aoIndex = aoSemantic == 8 ? 0 : 1;
                    var aoUv = buffer.AttributeOffset(aoSemantic, aoIndex) >= 0 ? new Vector2[buffer.Count] : null;
                    var tangents = buffer.AttributeOffset(3) >= 0 ? new Vector4[buffer.Count] : null;
                    var colors = buffer.AttributeOffset(5) >= 0 ? new Color32[buffer.Count] : null;
                    for (int vertex = 0; vertex < buffer.Count; vertex++)
                    {
                        positions[vertex] = V(buffer.FloatAttribute(vertex, 0, 3));
                        if (normals != null) normals[vertex] = V(buffer.FloatAttribute(vertex, 1, 3));
                        if (uv != null) { var t = buffer.FloatAttribute(vertex, 4, 2); uv[vertex] = new Vector2(t[0], FlipTextureV ? 1 - t[1] : t[1]); }
                        if (aoUv != null) { var t = buffer.FloatAttribute(vertex, aoSemantic, 2, aoIndex); aoUv[vertex] = new Vector2(t[0], FlipTextureV ? 1 - t[1] : t[1]); }
                        if (tangents != null) { var t = buffer.FloatAttribute(vertex, 3, 4); tangents[vertex] = new Vector4(t[0], t[1], t[2], FlipTextureV ? -t[3] : t[3]); }
                        if (colors != null) { int at = vertex * buffer.Stride + buffer.AttributeOffset(5); colors[vertex] = new Color32(buffer.Data[at], buffer.Data[at+1], buffer.Data[at+2], buffer.Data[at+3]); }
                    }
                    mesh.vertices = positions;
                    if (normals != null) mesh.normals = normals;
                    if (uv != null) mesh.uv = uv;
                    if (aoUv != null) mesh.uv2 = aoUv;
                    if (tangents != null) mesh.tangents = tangents;
                    if (colors != null) mesh.colors32 = colors;
                    var indices = new int[draw.IndexCount];
                    for (int i = 0; i < indices.Length; i++)
                    {
                        uint index = source.Indices[draw.IndexBuffer][draw.FirstIndex + i];
                        if (index >= buffer.Count) throw new FormatException("Triangle index exceeds vertex buffer.");
                        indices[i] = checked((int)index);
                    }
                    mesh.triangles = indices; mesh.RecalculateBounds();
                    var node = new GameObject(mesh.name); node.transform.SetParent(root.transform, false);
                    Renderer renderer;
                    if (bones.Length > 0 && buffer.AttributeOffset(6) >= 0 && buffer.AttributeOffset(7) >= 0)
                    {
                        var weights = new BoneWeight[buffer.Count];
                        for (int vertex = 0; vertex < weights.Length; vertex++)
                        {
                            var w = buffer.FloatAttribute(vertex, 6, 4); int offset = vertex * buffer.Stride + buffer.AttributeOffset(7);
                            var ids = new int[4];
                            for (int j = 0; j < 4; j++)
                            {
                                uint id = buffer.Data[offset + j];
                                if (geometry.BoneMapping.Length > 0 && w[j] != 0) id = geometry.BoneMapping[id];
                                if (w[j] != 0 && id >= bones.Length) throw new FormatException("Skin references missing bone.");
                                ids[j] = w[j] == 0 ? 0 : (int)id;
                            }
                            weights[vertex] = new BoneWeight { weight0=w[0],weight1=w[1],weight2=w[2],weight3=w[3],
                                boneIndex0=ids[0],boneIndex1=ids[1],boneIndex2=ids[2],boneIndex3=ids[3] };
                        }
                        var bind = new Matrix4x4[bones.Length];
                        for (int i = 0; i < bind.Length; i++)
                        {
                            var values = source.Bones[i].InverseBind3x4; var m = Matrix4x4.identity;
                            for (int row = 0; row < 3; row++) for (int col = 0; col < 4; col++) m[row,col] = values[row*4+col];
                            bind[i] = m;
                        }
                        mesh.bindposes = bind; mesh.boneWeights = weights;
                        var skinned = node.AddComponent<SkinnedMeshRenderer>(); skinned.sharedMesh = mesh; skinned.bones = bones; skinned.rootBone = bones[0];
                        skinned.quality = SkinQuality.Bone4;
                        skinned.localBounds = mesh.bounds; renderer = skinned;
                    }
                    else { node.AddComponent<MeshFilter>().sharedMesh = mesh; renderer = node.AddComponent<MeshRenderer>(); }
                    // Material slots are assigned by the original Prefab XML conversion, never guessed here.
                    node.SetActive(lod == 0); renderers.Add(renderer); distances.Add(draw.Distance);
                    context.AddObjectToAsset(mesh.name, mesh);
                }
            }
            provenance.SourceLodDistances = distances.ToArray(); provenance.SourceLodRenderers = renderers.ToArray();
            context.AddObjectToAsset("model", root); context.SetMainObject(root);
        }
    }
}
