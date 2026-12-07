// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.IO;
using System.Linq;
using System.Xml.Linq;
using MerchantKnights.Core;
using MerchantKnights.Editor;
using MerchantKnights.Runtime;
using NUnit.Framework;
using UnityEditor;
using UnityEngine;

namespace MerchantKnights.Tests
{
    public sealed class XmlAssetTests
    {
        private const string Mill = "building-roofs-v1/finished/htMill/Prefab.xml";
        [OneTimeSetUp] public void Convert() => UrhoXmlAssets.PrepareCalibration();
        private static string Attr(XElement node, string key, string fallback) => (string)node.Elements("attribute").SingleOrDefault(x => (string)x.Attribute("name") == key)?.Attribute("value") ?? fallback;
        private static void AssertNode(XElement expected, Transform actual)
        {
            Assert.That(actual.name, Is.EqualTo(Attr(expected,"Name","Node")));
            var p=UrhoXmlAssets.Floats(Attr(expected,"Position","0 0 0")); var q=UrhoXmlAssets.Floats(Attr(expected,"Rotation","1 0 0 0")); var s=UrhoXmlAssets.Floats(Attr(expected,"Scale","1 1 1"));
            Assert.That(actual.localPosition, Is.EqualTo(new Vector3(p[0],p[1],p[2])));
            Assert.That(Quaternion.Angle(actual.localRotation,new Quaternion(q[1],q[2],q[3],q[0])),Is.LessThan(.001f));
            Assert.That(actual.localScale,Is.EqualTo(new Vector3(s[0],s[1],s[2])));
            Assert.That(actual.gameObject.activeSelf,Is.EqualTo(Attr(expected,"Is Enabled","true")=="true"));
            foreach(var component in expected.Elements("component"))
            {
                var model=actual.GetComponentInChildren<UrhoImportedModel>(true);
                Assert.That(model,Is.Not.Null);
                string[] materials=Attr(component,"Material","").Split(';').Skip(1).ToArray();
                foreach(var renderer in model.SourceLodRenderers)
                {
                    int geometry=int.Parse(renderer.name.Substring(8,renderer.name.IndexOf("_LOD",StringComparison.Ordinal)-8));
                    string expectedPath=UrhoXmlAssets.CalibrationOutput+"/"+Path.ChangeExtension(materials[geometry],"mat");
                    Assert.That(AssetDatabase.GetAssetPath(renderer.sharedMaterial),Is.EqualTo(expectedPath));
                }
            }
            foreach(var child in expected.Elements("node")) AssertNode(child,actual.Find(Attr(child,"Name","Node")));
        }
        [Test] public void ConvertedMillPreservesEveryNamedNodePivotAndMaterialSlot()
        {
            var original=UrhoXmlAssets.Read(UrhoXmlAssets.CalibrationRoot+"/"+Mill);
            var converted=AssetDatabase.LoadAssetAtPath<GameObject>(UrhoXmlAssets.CalibrationOutput+"/"+Path.ChangeExtension(Mill,null)+"/Asset.prefab");
            Assert.That(converted,Is.Not.Null); AssertNode(original,converted.transform);
            Assert.That(converted.transform.Find("Door"),Is.Not.Null);
            Assert.That(converted.transform.Find("DoorRight"),Is.Not.Null);
            Assert.That(converted.transform.Find("Stair"),Is.Not.Null);
        }
        [Test] public void ExtraUrhoXAOUvAndTangentBasisSurviveMeshConversion()
        {
            foreach(string path in Directory.GetFiles(UrhoXmlAssets.CalibrationRoot,"*.mdl",SearchOption.AllDirectories))
            {
                var source=UrhoBinaryAssets.ReadModel(File.ReadAllBytes(path));
                foreach(var mesh in AssetDatabase.LoadAllAssetsAtPath(path).OfType<Mesh>())
                {
                    int geometry=int.Parse(mesh.name.Substring(8,mesh.name.IndexOf("_LOD",StringComparison.Ordinal)-8));
                    int lod=int.Parse(mesh.name.Substring(mesh.name.IndexOf("_LOD",StringComparison.Ordinal)+4));
                    var buffer=source.Vertices[source.Geometries[geometry].Lods[lod].VertexBuffer];
                    var uv=mesh.uv2; var normals=mesh.normals; var tangents=mesh.tangents;
                    Assert.That(uv.Length,Is.EqualTo(buffer.Count));
                    for(int i=0;i<buffer.Count;i++)
                    {
                        var ao=buffer.FloatAttribute(i,8,2); Assert.That(uv[i],Is.EqualTo(new Vector2(ao[0],1-ao[1])));
                        var t=buffer.FloatAttribute(i,3,4);var n=buffer.FloatAttribute(i,1,3);
                        var nativeBitangent=Vector3.Cross(new Vector3(t[0],t[1],t[2]),new Vector3(n[0],n[1],n[2]))*t[3];
                        var unityBitangent=Vector3.Cross(normals[i],new Vector3(tangents[i].x,tangents[i].y,tangents[i].z))*tangents[i].w;
                        Assert.That(Vector3.Distance(nativeBitangent,unityBitangent),Is.LessThan(1e-6f));
                    }
                }
            }
        }
        [Test] public void SourceTextureConfigurationControlsColorSpaceWrapAndPrecision()
        {
            string root=UrhoXmlAssets.CalibrationRoot+"/scheme1-v4/shared/Textures/TimberAndStone_";
            var color=(TextureImporter)AssetImporter.GetAtPath(root+"D.png");
            var normal=(TextureImporter)AssetImporter.GetAtPath(root+"N.png");
            Assert.That(color.sRGBTexture,Is.True); Assert.That(normal.sRGBTexture,Is.False);
            Assert.That(normal.textureType,Is.EqualTo(TextureImporterType.Default));
            Assert.That(normal.textureCompression,Is.EqualTo(TextureImporterCompression.Uncompressed));
            Assert.That(normal.wrapModeU,Is.EqualTo(TextureWrapMode.Clamp)); Assert.That(normal.wrapModeV,Is.EqualTo(TextureWrapMode.Clamp));
            Assert.That(color.mipmapEnabled,Is.True);
        }
        [Test] public void PackedAndTransparentMaterialsRetainTheOriginalFactors()
        {
            var packed=AssetDatabase.LoadAssetAtPath<Material>(UrhoXmlAssets.CalibrationOutput+"/tripo-cast-v1/utBaker/material.mat");
            Assert.That(packed.GetFloat("_UsePacked"),Is.EqualTo(1)); Assert.That(packed.GetFloat("_TextureRoughnessFactor"),Is.EqualTo(1));
            Assert.That(packed.GetTexture("_PackedMap"),Is.Not.Null);
            var glass=AssetDatabase.LoadAssetAtPath<Material>(UrhoXmlAssets.CalibrationOutput+"/scheme1-v4/shared/Materials/LeadedGlass.mat");
            Assert.That(glass.shader.name,Is.EqualTo("MerchantKnights/LegacyPbrAlpha"));
            Assert.That(glass.GetVector("_MatDiffColor").w,Is.EqualTo(.25f)); Assert.That(glass.GetFloat("_Roughness"),Is.EqualTo(.16f));
            foreach(var shader in new[]{packed.shader,glass.shader}) Assert.That(ShaderUtil.ShaderHasError(shader),Is.False,shader.name);
        }
    }
}
