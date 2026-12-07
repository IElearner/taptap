// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.IO;
using System.Linq;
using System.Security.Cryptography;
using MerchantKnights.Core;
using Newtonsoft.Json.Linq;
using NUnit.Framework;
using UnityEngine;

namespace MerchantKnights.Tests
{
    public class BinaryAssetTests
    {
        private static string Root => Path.GetFullPath(Path.Combine(Application.dataPath, "../..", ".local-fixtures/assets"));
        private static JObject Expected() => JObject.Parse(File.ReadAllText(Path.Combine(Root, "expectations.json")));
        private static string Sha(byte[] bytes)
        {
            using var sha = SHA256.Create();
            return BitConverter.ToString(sha.ComputeHash(bytes)).Replace("-", "").ToLowerInvariant();
        }
        private static string Bits(float value) => unchecked((uint)BitConverter.SingleToInt32Bits(value)).ToString("x8");

        [Test]
        public void ShippedModelsRetainAllVertexBytesDrawsAndBoneTransforms()
        {
            foreach (var expected in (JArray)Expected()["models"])
            {
                var bytes = File.ReadAllBytes(Path.Combine(Root, (string)expected["file"]));
                Assert.That(Sha(bytes), Is.EqualTo((string)expected["sha256"]));
                var actual = UrhoBinaryAssets.ReadModel(bytes);
                Assert.That(actual.Vertices.Length, Is.EqualTo(expected["buffers"].Count()));
                for (int i = 0; i < actual.Vertices.Length; i++)
                {
                    var v = actual.Vertices[i]; var e = expected["buffers"][i];
                    Assert.That(v.Count, Is.EqualTo((int)e["count"])); Assert.That(v.Stride, Is.EqualTo((int)e["stride"]));
                    Assert.That(Sha(v.Data), Is.EqualTo((string)e["sha256"]));
                    CollectionAssert.AreEqual(e["elements"].Values<uint>().ToArray(), v.Elements);
                }
                CollectionAssert.AreEqual(expected["indexCounts"].Values<int>().ToArray(), actual.Indices.Select(x => x.Length).ToArray());
                Assert.That(actual.Geometries.Length, Is.EqualTo(expected["geometries"].Count()));
                for (int i = 0; i < actual.Geometries.Length; i++)
                {
                    var a = actual.Geometries[i]; var e = expected["geometries"][i];
                    CollectionAssert.AreEqual(e["boneMapping"].Values<uint>().ToArray(), a.BoneMapping);
                    Assert.That(a.Lods.Length, Is.EqualTo(e["lods"].Count()));
                    for (int j = 0; j < a.Lods.Length; j++)
                    {
                        var draw = a.Lods[j]; var d = e["lods"][j];
                        Assert.That(draw.Distance, Is.EqualTo((float)d["distance"]));
                        Assert.That(draw.Primitive, Is.EqualTo((uint)d["primitive"]));
                        Assert.That(draw.VertexBuffer, Is.EqualTo((uint)d["vb"])); Assert.That(draw.IndexBuffer, Is.EqualTo((uint)d["ib"]));
                        Assert.That(draw.FirstIndex, Is.EqualTo((uint)d["first"])); Assert.That(draw.IndexCount, Is.EqualTo((uint)d["count"]));
                    }
                }
                Assert.That(actual.Bones.Length, Is.EqualTo(expected["bones"].Count()));
                for (int i = 0; i < actual.Bones.Length; i++)
                {
                    var b = actual.Bones[i]; var e = expected["bones"][i];
                    Assert.That(b.Name, Is.EqualTo((string)e["name"])); Assert.That(b.Parent, Is.EqualTo((uint)e["parent"]));
                    CollectionAssert.AreEqual(e["transformBits"].Values<string>().ToArray(),
                        b.Position.Concat(b.RotationWxyz).Concat(b.Scale).Concat(b.InverseBind3x4).Select(Bits).ToArray());
                }
                CollectionAssert.AreEqual(expected["bounds"].Values<float>().ToArray(), actual.Bounds);
            }
        }

        [Test]
        public void ShippedAnimationRetainsEveryChannelAndKeyBit()
        {
            var expected = Expected()["animation"];
            var actual = UrhoBinaryAssets.ReadAnimation(File.ReadAllBytes(Path.Combine(Root, (string)expected["file"])));
            Assert.That(actual.Name, Is.EqualTo((string)expected["name"])); Assert.That(actual.Duration, Is.EqualTo((float)expected["duration"]));
            Assert.That(actual.Tracks.Length, Is.EqualTo(expected["tracks"].Count()));
            for (int i = 0; i < actual.Tracks.Length; i++)
            {
                var track = actual.Tracks[i]; var e = expected["tracks"][i];
                Assert.That(track.BoneName, Is.EqualTo((string)e["bone"])); Assert.That(track.Channels, Is.EqualTo((byte)e["channels"]));
                Assert.That(track.Keys.Length, Is.EqualTo(e["keysBits"].Count()));
                for (int j = 0; j < track.Keys.Length; j++) CollectionAssert.AreEqual(e["keysBits"][j].Values<string>().ToArray(), track.Keys[j].Select(Bits).ToArray());
            }
        }
    }
}
