// SPDX-License-Identifier: AGPL-3.0-only
using System;
using MerchantKnights.Core;
using MerchantKnights.Runtime;
using NUnit.Framework;
using UnityEngine;

namespace MerchantKnights.Tests
{
    public sealed class EnvironmentTests
    {
        [OneTimeSetUp]public void Prepare()=>MerchantKnights.Editor.PrepareTownCatalog.Run();
        [Test]public void OriginalEnvironmentSelectsImportedTreesWithoutMutatingWorldActorsOrCargo()
        {
            using var authority=new LuaAuthority(Resources.Load<TextAsset>("LegacyAuthority.lua").text,true);authority.NewGame("peace","normal",17);
            authority.EnableGeometryRecording(Resources.Load<TextAsset>("LegacyGraphics.lua").text);
            string before=authority.Snapshot();var frame=(LuaTable)ExactSaveCodec.Decode(authority.EnvironmentInstances()).Data;
            Assert.That(frame.Table("instances").Count,Is.EqualTo(13));Assert.That(authority.Snapshot(),Is.EqualTo(before));
            var catalog=Resources.Load<TownAssetCatalog>("Town/catalog");var store=new TownAssetStore();
            foreach(LuaTable row in frame.Table("instances").Values)
            {
                var model=store.Load<GameObject>(catalog.EnvironmentProp((string)row.Get("kind")));Assert.That(model.GetComponent<UrhoImportedModel>(),Is.Not.Null);
                Assert.That(model.GetComponentsInChildren<MeshFilter>().Length,Is.GreaterThan(0));
            }
            authority.TerrainGeometry();Assert.That(RecordedGeometry.Decode(authority.TerrainGeometry()).Length,Is.EqualTo(0));
            authority.EnvironmentInstances();Assert.That(RecordedGeometry.Decode(authority.TerrainGeometry()).Length,Is.EqualTo(0),"Unchanged forest/crop reads must not rebuild terrain or field beds.");
            authority.Step(100);authority.Check();before=authority.Snapshot();authority.EnvironmentInstances();Assert.That(authority.Snapshot(),Is.EqualTo(before));
        }
    }
}
