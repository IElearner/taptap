// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Linq;
using MerchantKnights.Core;
using MerchantKnights.Runtime;
using NUnit.Framework;
using UnityEngine;

namespace MerchantKnights.Tests
{
    public sealed class InteractionGeometryTests
    {
        [Test]public void EveryOriginalPreviewEdgeSurvivesAndCancellationReleasesMeshes()
        {
            using var authority=new LuaAuthority(Resources.Load<TextAsset>("LegacyAuthority.lua").text,true);
            using var widgets=authority.CreateInterface(Resources.Load<TextAsset>("LegacyFrontend.lua").text,Resources.Load<TextAsset>("LegacyInterface.lua").text,new GenerationSaveStore(new Files()));
            authority.EnablePresentation(Resources.Load<TextAsset>("LegacyPresentation.lua").text);authority.NewGame("peace","normal",17);
            authority.EnableGeometryRecording(Resources.Load<TextAsset>("LegacyGraphics.lua").text);authority.PresentationFrame(0);widgets.StartTown(1280,960);
            var root=new GameObject("PreviewGeometryTest");
            try
            {
                var view=root.AddComponent<TownTerrainView>();view.RemoveDisabledChunks=true;view.Bind(Resources.Load<TownAssetCatalog>("Town/catalog"),new TownAssetStore());
                widgets.TownAction("placeBuilding","htWoodcutters");widgets.TownPointer("preview",11,8);
                byte[] bytes=widgets.TownGeometry();var chunks=RecordedGeometry.Decode(bytes);
                Assert.That(chunks.Count(x=>x.Name.Contains("CellEdge")),Is.GreaterThan(4));Assert.That(chunks.Select(x=>x.Name).Distinct().Count(),Is.EqualTo(chunks.Length));
                view.Apply(bytes);Assert.That(view.ChunkCount,Is.EqualTo(chunks.Length));Assert.That(view.VertexCount,Is.GreaterThan(0));
                widgets.TownAction("cancelPlacement");view.Apply(widgets.TownGeometry());Assert.That(view.ChunkCount,Is.Zero);Assert.That(view.VertexCount,Is.Zero);
                Assert.That(root.GetComponentsInChildren<MeshFilter>(true),Is.Empty);
            }
            finally{UnityEngine.Object.DestroyImmediate(root);}
        }
        [Test]public void ActualLegalConstructionUsesPartialOriginalMeshPrefixes()
        {
            using var authority=new LuaAuthority(Resources.Load<TextAsset>("LegacyAuthority.lua").text,true);authority.NewGame("peace","normal",17);
            authority.EnableGeometryRecording(Resources.Load<TextAsset>("LegacyGraphics.lua").text);
            Assert.That(authority.Command(new LuaTable{{"kind","planBuilding"},{"houseType","htWoodcutters"},{"x",11L},{"y",8L}}),Is.True);authority.Step(600);
            string before=authority.Snapshot();var frame=(LuaTable)ExactSaveCodec.Decode(authority.ConstructionFrame(60)).Data;
            Assert.That(frame.Table("assemblies").Count,Is.GreaterThan(0));
            var root=new GameObject("ConstructionGeometryTest");
            try
            {
                var catalog=Resources.Load<TownAssetCatalog>("Town/catalog");var store=new TownAssetStore();var view=root.AddComponent<TownConstructionView>();view.Bind(catalog,store,catalog.ConstructionPrefab,catalog.ConstructionRanges);
                foreach(string path in view.RequiredModels(frame).Distinct())store.Load<GameObject>(path);
                view.Apply(frame,authority.ConstructionGeometry());Assert.That(view.AssemblyCount,Is.GreaterThan(0));
                long actual=root.GetComponentsInChildren<MeshFilter>(true).Where(x=>x.sharedMesh.name.StartsWith("OriginalConstruction-",StringComparison.Ordinal)).Sum(x=>(long)x.sharedMesh.triangles.Length);
                Assert.That(actual,Is.GreaterThan(0));
                long full=frame.Table("assemblies").Values.Cast<LuaTable>().Sum(row=>store.Get<GameObject>(catalog.ConstructionPrefab((string)row.Get("prefab"))).GetComponentsInChildren<MeshFilter>(true).Sum(x=>(long)x.sharedMesh.triangles.Length));
                Assert.That(actual,Is.LessThan(full));Assert.That(authority.Snapshot(),Is.EqualTo(before));authority.Check();
            }
            finally{UnityEngine.Object.DestroyImmediate(root);}
        }
        private sealed class Files:ISaveFiles
        {
            private readonly System.Collections.Generic.Dictionary<string,string> files=new System.Collections.Generic.Dictionary<string,string>();
            public bool Exists(string name)=>files.ContainsKey(name);public string Read(string name)=>files[name];public void Write(string name,string value)=>files[name]=value;
        }
    }
}
