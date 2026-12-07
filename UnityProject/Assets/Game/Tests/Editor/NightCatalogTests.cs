// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.IO;
using System.Linq;
using MerchantKnights.Runtime;
using Newtonsoft.Json.Linq;
using NUnit.Framework;
using UnityEditor;
using UnityEngine;
namespace MerchantKnights.Tests
{
 public sealed class NightCatalogTests
 {
  [Test]public void InnNightSplitKeepsOriginalVertexAttributesAndOriginalRecordedIndexRuns()
  {
   var data=JObject.Parse(File.ReadAllText("Assets/Game/Imported/night-assets.json"));var inn=data["inn"];var catalog=Resources.Load<TownProductionObjectCatalog>("Night/catalog");Assert.That(catalog,Is.Not.Null);
   var original=AssetDatabase.LoadAssetAtPath<GameObject>("Assets/Game/Imported/Legacy/"+(string)inn["source"]);var variant=Resources.Load<GameObject>(catalog.Model((string)inn["modelKey"]));
   var source=original.GetComponent<UrhoImportedModel>();var split=variant.GetComponent<UrhoImportedModel>();Assert.That(split.SourceSha256,Is.EqualTo(source.SourceSha256));Assert.That(split.SourceLodRenderers.Length,Is.EqualTo(2));
   var sourceMesh=source.SourceLodRenderers[0].GetComponent<MeshFilter>().sharedMesh;var indices=((JArray)inn["recordedVariant"]["indices"]).Select(x=>(int)x).ToArray();
   for(int i=0;i<2;i++)
   {
    var mesh=split.SourceLodRenderers[i].GetComponent<MeshFilter>().sharedMesh;var range=inn["recordedVariant"]["ranges"][i];
    Assert.That(mesh.vertices,Is.EqualTo(sourceMesh.vertices));Assert.That(mesh.normals,Is.EqualTo(sourceMesh.normals));Assert.That(mesh.uv,Is.EqualTo(sourceMesh.uv));Assert.That(mesh.tangents,Is.EqualTo(sourceMesh.tangents));
    Assert.That(mesh.triangles,Is.EqualTo(indices.Skip((int)range["first"]).Take((int)range["count"]).ToArray()));
   }
   Assert.That(Shader.Find("MerchantKnights/ValleyRain"),Is.Not.Null);Assert.That(Shader.Find("MerchantKnights/ValleyRain").isSupported,Is.True);
  }
 }
}
