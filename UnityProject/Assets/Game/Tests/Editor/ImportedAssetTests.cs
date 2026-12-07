// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.IO;
using System.Linq;
using MerchantKnights.Core;
using MerchantKnights.Runtime;
using NUnit.Framework;
using UnityEditor;
using UnityEngine;

namespace MerchantKnights.Tests
{
    public class ImportedAssetTests
    {
        private const string Folder = "Assets/Game/Calibration/";
        [Test]
        public void UnityMeshConversionPreservesOriginalPositionsAndDrawIndices()
        {
            for (int index = 0; index < 3; index++)
            {
                string path = Folder + "model-" + index + ".mdl";
                var original = UrhoBinaryAssets.ReadModel(File.ReadAllBytes(path));
                var imported = AssetDatabase.LoadAssetAtPath<GameObject>(path);
                Assert.That(imported, Is.Not.Null);
                var meshes = AssetDatabase.LoadAllAssetsAtPath(path).OfType<Mesh>().ToArray();
                Assert.That(meshes.Length, Is.EqualTo(original.Geometries.Sum(x => x.Lods.Length)));
                for (int geometry = 0; geometry < original.Geometries.Length; geometry++)
                for (int lod = 0; lod < original.Geometries[geometry].Lods.Length; lod++)
                {
                    var draw = original.Geometries[geometry].Lods[lod]; var buffer = original.Vertices[draw.VertexBuffer];
                    var mesh = meshes.Single(x => x.name == "Geometry" + geometry + "_LOD" + lod);
                    var vertices = mesh.vertices; Assert.That(vertices.Length, Is.EqualTo(buffer.Count));
                    for (int i = 0; i < vertices.Length; i++)
                    {
                        var p = buffer.FloatAttribute(i, 0, 3);
                        Assert.That(vertices[i], Is.EqualTo(new Vector3(p[0],p[1],p[2])));
                    }
                    CollectionAssert.AreEqual(original.Indices[draw.IndexBuffer].Skip((int)draw.FirstIndex).Take((int)draw.IndexCount).Select(x => (int)x).ToArray(), mesh.triangles);
                }
            }
        }

        [Test]
        public void OriginalBindPoseSkinsBackToTheOriginalCharacterMesh()
        {
            var prefab = AssetDatabase.LoadAssetAtPath<GameObject>(Folder + "model-1.mdl");
            var instance = UnityEngine.Object.Instantiate(prefab);
            try
            {
                var renderers = instance.GetComponentsInChildren<SkinnedMeshRenderer>();
                Assert.That(renderers.Length, Is.GreaterThan(0));
                foreach (var renderer in renderers)
                {
                    var baked = new Mesh(); renderer.BakeMesh(baked);
                    var expected = renderer.sharedMesh.vertices; var actual = baked.vertices;
                    float maximumError = 0;
                    for (int i = 0; i < expected.Length; i++) maximumError = Math.Max(maximumError, Vector3.Distance(expected[i], actual[i]));
                    UnityEngine.Object.DestroyImmediate(baked);
                    Assert.That(maximumError, Is.LessThan(.002f), renderer.name + " bind space mismatch");
                }
            }
            finally { UnityEngine.Object.DestroyImmediate(instance); }
        }

        [Test]
        public void ImportedAnimationRetainsAllKeysAndFindsTheOriginalBones()
        {
            var original = UrhoBinaryAssets.ReadAnimation(File.ReadAllBytes(Folder + "baker.ani"));
            var imported = AssetDatabase.LoadAssetAtPath<UrhoAnimationAsset>(Folder + "baker.ani");
            Assert.That(imported.Duration, Is.EqualTo(original.Duration));
            for (int i = 0; i < original.Tracks.Length; i++) CollectionAssert.AreEqual(original.Tracks[i].Keys.SelectMany(x => x).ToArray(), imported.Tracks[i].Keys);
            var instance = UnityEngine.Object.Instantiate(AssetDatabase.LoadAssetAtPath<GameObject>(Folder + "model-1.mdl"));
            try
            {
                var sampler = instance.AddComponent<UrhoPoseSampler>();sampler.Bind(instance.GetComponent<UrhoImportedModel>());sampler.SetAnimation(imported);
                sampler.Sample(0);sampler.Sample(imported.Duration / 2);sampler.Sample(imported.Duration);
            }
            finally { UnityEngine.Object.DestroyImmediate(instance); }
        }
    }
}
