// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.IO;
using System.Linq;
using System.Security.Cryptography;
using Newtonsoft.Json.Linq;
using MerchantKnights.Core;
using MerchantKnights.Runtime;
using NUnit.Framework;
using UnityEditor;
using UnityEngine;

namespace MerchantKnights.Tests
{
    public sealed class TownIntegrationTests
    {
        [OneTimeSetUp]public void Prepare()=>MerchantKnights.Editor.PrepareTownCatalog.Run();
        [Test] public void NativeByteBridgePreservesEveryByteIncludingNulAndInvalidUtf8()
        {
            using var vm=new NativeLuaState();
            byte[] result=vm.ExecuteBytes("local bytes={};for i=0,255 do bytes[#bytes+1]=string.char(i)end;return table.concat(bytes)");
            CollectionAssert.AreEqual(Enumerable.Range(0,256).Select(x=>(byte)x).ToArray(),result);
        }
        [Test] public void CatalogReferencesOnlyMetadataUntilAnIndividualResourceIsRequested()
        {
            var catalog=Resources.Load<TownAssetCatalog>("Town/catalog");Assert.That(catalog,Is.Not.Null,"Run prepare_town_assets.py and PrepareTownCatalog.Run.");
            Assert.That(catalog.Buildings.Length,Is.EqualTo(35));Assert.That(catalog.Actors.Length,Is.EqualTo(68));
            string[] dependencies=AssetDatabase.GetDependencies(AssetDatabase.GetAssetPath(catalog),true);
            Assert.That(dependencies.Any(x=>x.EndsWith(".mdl")||x.EndsWith(".ani")||x.EndsWith(".png")||x.EndsWith(".jpg")),Is.False,"Catalog must not eagerly load the whole adopted library.");
            Assert.That(catalog.Actor("utBuilder","htStore").Role,Is.EqualTo("utBuilder"));
        }
        [Test] public void RecordedTerrainMatchesLuaOracleAndAnUnchangedReadReturnsNoGeometry()
        {
            using var authority=new LuaAuthority(Resources.Load<TextAsset>("LegacyAuthority.lua").text,true);
            authority.NewGame("peace","normal",17);
            string before=authority.Snapshot();
            authority.EnableGeometryRecording(Resources.Load<TextAsset>("LegacyGraphics.lua").text);
            byte[] data=authority.TerrainGeometry();
            var fixture=Path.GetFullPath(Path.Combine(Application.dataPath,"../../.local-fixtures/formal-terrain-seed17.mkg"));
            var decoded=RecordedGeometry.Decode(data);Assert.That(decoded.Length,Is.GreaterThan(10));Assert.That(decoded.Sum(x=>x.Groups.Sum(g=>g.Count)),Is.GreaterThan(10000));
            var expected=RecordedGeometry.Decode(File.ReadAllBytes(fixture)).ToDictionary(x=>x.Name);
            Assert.That(decoded.Length,Is.EqualTo(expected.Count));
            // The original road renderer traverses Lua hash tables; independent VMs
            // can emit chunks and complete triangles in a different legal order.
            // Compare every original float bit while retaining each triangle's winding.
            foreach(var chunk in decoded)
            {
                var source=expected[chunk.Name];Assert.That(chunk.Enabled,Is.EqualTo(source.Enabled));Assert.That(chunk.CastShadows,Is.EqualTo(source.CastShadows));
                Assert.That(chunk.Groups.Length,Is.EqualTo(source.Groups.Length));
                for(int i=0;i<chunk.Groups.Length;i++)
                {
                    var a=source.Groups[i];var b=chunk.Groups[i];Assert.That(a.Count,Is.EqualTo(b.Count));
                    Assert.That(JToken.DeepEquals(JToken.Parse(a.MaterialJson),JToken.Parse(b.MaterialJson)),Is.True,chunk.Name+" material");
                    CollectionAssert.AreEqual(Triangles(a),Triangles(b),chunk.Name+" original vertex bits");
                }
            }
            Assert.That(RecordedGeometry.Decode(authority.TerrainGeometry()).Length,Is.EqualTo(0));
            Assert.That(authority.Snapshot(),Is.EqualTo(before));
        }
        private static string[] Triangles(RecordedGeometryGroup group)
        {
            using var hash=SHA256.Create();var triangle=new byte[192];var values=new string[group.Count/3];
            for(int i=0;i<values.Length;i++){Buffer.BlockCopy(group.Vertices,i*192,triangle,0,192);values[i]=Convert.ToBase64String(hash.ComputeHash(triangle));}
            Array.Sort(values,StringComparer.Ordinal);return values;
        }
        [Test] public void LiveTownUsesAdoptedBuildingsAndSkinsAndKeepsAuthorityParityThrough100Ticks()
        {
            var root=new GameObject("TownIntegrationTest");var game=root.AddComponent<TownSession>();game.AutoStart=false;
            try
            {
                game.InitializeSynchronously();Assert.That(game.BuildingCount,Is.EqualTo(4));Assert.That(game.ActorCount,Is.EqualTo(9));
                for(int i=0;i<100;i++)game.Advance(.1);
                game.Authority.Check();Assert.That(game.Tick,Is.EqualTo(100));Assert.That(game.Failure,Is.Null);
                string fixture=Path.GetFullPath(Path.Combine(Application.dataPath,"../../.local-fixtures/formal-native-peace-seed17-tick100.exact2.json"));
                var expected=(LuaTable)ExactSaveCodec.Decode(File.ReadAllText(fixture)).Data;
                // The real release Scene calls restoreGameSpeed: public 1x saves old multiplier 2.
                // The NativeSession-only oracle deliberately has no frontend speed initialization.
                expected.Table("world")["speed"]=2L;
                Assert.That(ExactSaveCodec.Exact(expected,ExactSaveCodec.Decode(game.Authority.Snapshot()).Data),Is.True);
                Assert.That(root.GetComponentsInChildren<SkinnedMeshRenderer>().Length,Is.GreaterThanOrEqualTo(9));
            }
            finally{UnityEngine.Object.DestroyImmediate(root);}
        }
    }
}
