// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Text;
using MerchantKnights.Core;
using MerchantKnights.Runtime;
using NUnit.Framework;
using UnityEngine;

namespace MerchantKnights.Tests
{
    public sealed class InteractionGeometryTests
    {
        [Test]public void MineralInspectionHasAllOriginalIcons()
        {
            var assets=new OriginalUiAssets();
            foreach(string kind in new[]{"stone","coal","iron","gold"})
                Assert.That(assets.Texture("deposit-outcrops-v1/icons/"+kind+".png"),Is.Not.Null);
        }

        [Test]public void PickingPreservesMineralsOcclusionAndTiesAcrossViewUpdates()
        {
            var root=new GameObject("IndexedPickingTest");
            var mesh=new Mesh();
            var propPrefab=new GameObject("IndexedPropSource");
            var propCatalog=ScriptableObject.CreateInstance<TownAssetCatalog>();
            try
            {
                var session=root.AddComponent<TownSession>();session.AutoStart=false;
                var cameraRoot=new GameObject("Camera");cameraRoot.transform.SetParent(root.transform,false);
                var camera=cameraRoot.AddComponent<Camera>();camera.orthographic=true;
                camera.transform.position=new Vector3(0,0,-10);
                var rig=root.AddComponent<TownCameraRig>();rig.Camera=camera;session.CameraRig=rig;
                var interaction=root.AddComponent<TownInteraction>();interaction.Session=session;
                var terrainRoot=new GameObject("Terrain");terrainRoot.transform.SetParent(root.transform,false);
                var terrain=terrainRoot.AddComponent<TownTerrainView>();
                terrain.Bind(Resources.Load<TownAssetCatalog>("Town/catalog"),new TownAssetStore(),indexPicking:true);
                const BindingFlags privateInstance=BindingFlags.NonPublic|BindingFlags.Instance;
                typeof(TownSession).GetProperty(nameof(TownSession.Terrain)).SetValue(session,terrain);
                typeof(TownSession).GetField("frame",privateInstance).SetValue(session,new LuaTable{{"units",new LuaTable()}});
                var hit=typeof(TownInteraction).GetMethod("Hit",privateInstance);
                var point=(Vector2)camera.WorldToScreenPoint(Vector3.zero);
                void Check(string kind,long id)
                {
                    var args=new object[]{point,null,0L};hit.Invoke(interaction,args);
                    Assert.That(args[1],Is.EqualTo(kind));Assert.That(args[2],Is.EqualTo(id));
                }

                var deposit=new GameObject("/OriginalGeology/Deposit_17/Geology/Generated1-1");
                deposit.transform.SetParent(root.transform,false);
                mesh.vertices=new[]{new Vector3(-2,-2,0),new Vector3(2,-2,0),new Vector3(0,2,0)};
                mesh.triangles=new[]{0,1,2};mesh.RecalculateBounds();
                deposit.AddComponent<MeshFilter>().sharedMesh=mesh;deposit.AddComponent<MeshRenderer>();

                terrain.Apply(PickingGeometry(50,-1,true,12));
                Check("resource",17);
                terrain.Apply(PickingGeometry(0,-1,true));
                Check(null,0);
                terrain.Apply(PickingGeometry(0,0,true));
                Check(null,0); // At equal depth, the terrain comes first in the hierarchy.
                terrain.Apply(PickingGeometry(0,0,false));
                Check("resource",17);

                var props=new GameObject("Environment");props.transform.SetParent(root.transform,false);
                var environment=props.AddComponent<TownEnvironmentView>();
                typeof(TownSession).GetProperty(nameof(TownSession.EnvironmentView)).SetValue(session,environment);
                propPrefab.AddComponent<MeshFilter>().sharedMesh=mesh;propPrefab.AddComponent<MeshRenderer>();
                propCatalog.Props=new[]{new TownResource{LegacyPath="test-prop",ModelResource="test-prefab"}};
                var store=new TownAssetStore();
                var loaded=(Dictionary<string,UnityEngine.Object>)typeof(TownAssetStore).GetField("loaded",privateInstance).GetValue(store);
                loaded.Add("test-prefab",propPrefab);
                LuaTable Position(double x,double y,double z)=>new LuaTable{[1L]=x,[2L]=y,[3L]=z};
                var row=new LuaTable{{"kind","test-prop"},{"position",Position(50,0,-1)},{"scale",Position(1,1,1)},
                    {"rotation",new LuaTable{[1L]=0d,[2L]=0d,[3L]=0d,[4L]=1d}}};
                var instances=new LuaTable{[1L]=row};
                var scene=new LuaTable{{"instances",instances}};
                environment.Apply(scene,propCatalog,store);Check("resource",17);
                row["position"]=Position(0,0,-1);
                environment.Apply(scene,propCatalog,store);Check(null,0);
                instances.Clear();
                environment.Apply(scene,propCatalog,store);Check("resource",17);

                deposit.name="/OriginalGeology/Deposit_17_scaffolding/Geometry";
                Check(null,0);
            }
            finally
            {
                UnityEngine.Object.DestroyImmediate(root);UnityEngine.Object.DestroyImmediate(propPrefab);
                UnityEngine.Object.DestroyImmediate(propCatalog);UnityEngine.Object.DestroyImmediate(mesh);
            }
        }

        private static byte[] PickingGeometry(float x,float z,bool enabled,int others=0)
        {
            using var stream=new MemoryStream();using var writer=new BinaryWriter(stream);
            writer.Write(Encoding.ASCII.GetBytes("MKG2"));writer.Write(1+others);
            void Text(string value){var bytes=Encoding.UTF8.GetBytes(value);writer.Write(bytes.Length);writer.Write(bytes);}
            void Triangle(float center,float depth)
            {
                foreach(var p in new[]{new Vector3(center-2,-2,depth),new Vector3(center+2,-2,depth),new Vector3(center,2,depth)})
                {
                    writer.Write(p.x);writer.Write(p.y);writer.Write(p.z);
                    for(int i=0;i<13;i++)writer.Write(0f);
                }
            }
            for(int i=0;i<=others;i++)
            {
                Text("PickPatch-"+i);writer.Write(enabled?1:0);writer.Write(enabled?1:0);
                if(!enabled)continue;
                Text("{}");writer.Write(99);
                for(int t=0;t<32;t++)Triangle(30+i*10,z);
                Triangle(x+i*10,z);
            }
            writer.Flush();return stream.ToArray();
        }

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
