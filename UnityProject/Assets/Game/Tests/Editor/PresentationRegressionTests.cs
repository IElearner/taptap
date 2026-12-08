// SPDX-License-Identifier: AGPL-3.0-only
using System.Linq;
using MerchantKnights.Core;
using MerchantKnights.Runtime;
using NUnit.Framework;
using UnityEditor;
using UnityEngine;

namespace MerchantKnights.Tests
{
    public sealed class PresentationRegressionTests
    {
        [OneTimeSetUp]public void Prepare()=>MerchantKnights.Editor.PrepareTownCatalog.Run();
        [Test]public void CarryingWorkerActuallyMovesFootBonesWhileTraversingTheOriginalRoute()
        {
            var root=new GameObject("CarrierFootRegression");var game=root.AddComponent<TownSession>();game.AutoStart=false;game.BundledReview=true;
            try
            {
                game.InitializeSynchronously();var actor=root.transform.Find("Unit-635");Assert.That(actor,Is.Not.Null);
                var foot=actor.GetComponentInChildren<UrhoImportedModel>().Bones.Single(x=>x.name=="mixamorig:LeftFoot");var initial=foot.localRotation;var initialPosition=actor.position;float largest=0;
                for(int i=0;i<30;i++){game.Advance(1d/30);largest=Mathf.Max(largest,Quaternion.Angle(initial,foot.localRotation));}
                Assert.That(Vector3.Distance(initialPosition,actor.position),Is.GreaterThan(.5f));
                Assert.That(largest,Is.GreaterThan(5f),"A translated carrier must sample the original moving foot tracks, not slide in a fixed pose.");
                game.Authority.Check();
            }
            finally{Object.DestroyImmediate(root);}
        }
        [Test]public void DetailedBuildingsUseResolvedInteriorsAndEveryDeclaredProductionReplacement()
        {
            var catalog=Resources.Load<TownAssetCatalog>("Town/catalog");
            foreach(var pair in new[]{new[]{"htBakery","interiors-v1/buildings/htBakery/Meshes/InteriorsV1.mdl","production-motion-v3/candidates/htBakery/InteriorsV1.mdl"},new[]{"htStoneWorks","interiors-v1/buildings/htStoneWorks/Meshes/Structure.mdl","production-motion-amplitude-v1/htStoneWorks/Structure.mdl"},new[]{"htStoneWorks","interiors-v1/buildings/htStoneWorks/Meshes/InteriorsV1.mdl","production-motion-amplitude-v1/htStoneWorks/InteriorsV1.mdl"}})
            {
                var source=AssetDatabase.LoadAssetAtPath<GameObject>(MerchantKnights.Editor.UrhoXmlAssets.TownRoot+"/"+pair[1]).GetComponent<UrhoImportedModel>();
                var replacement=AssetDatabase.LoadAssetAtPath<GameObject>(MerchantKnights.Editor.UrhoXmlAssets.TownRoot+"/"+pair[2]).GetComponent<UrhoImportedModel>();
                foreach(var variant in catalog.Building(pair[0]).Interiors)
                {
                    Assert.That(variant.LegacyPath.EndsWith("/BasePrefab.xml"),Is.False,"The live cast-station selection must resolve the complete interior.");
                    var prefab=Resources.Load<GameObject>(variant.Resource);var models=prefab.GetComponentsInChildren<UrhoImportedModel>(true);
                    Assert.That(models.Any(x=>x.SourceSha256==replacement.SourceSha256),Is.True,pair[0]+" production replacement missing");
                    Assert.That(models.Any(x=>x.SourceSha256==source.SourceSha256),Is.False,pair[0]+" retains the superseded furniture");
                }
            }
        }
        [Test]public void BakerInspectionUsesTheLiveInteriorAndAuthoredDoughMotion()
        {
            var root=new GameObject("BakerWorkpieceRegression");var game=root.AddComponent<TownSession>();game.AutoStart=false;game.BundledReview=true;
            try
            {
                game.InitializeSynchronously();var actor=(LuaTable)game.PoseFrame.Table("units")[1731L];
                var world=((LuaTable)ExactSaveCodec.Decode(game.Authority.Snapshot()).Data).Table("world");
                long building=((LuaTable)world.Table("units")[1731L]).Integer("workplaceId");game.InspectBuilding(building);
                var view=root.transform.Find("Building-"+building).GetComponent<TownBuildingView>();Assert.That(view.Detailed,Is.True);
                var dough=view.DetailRoot.GetComponentsInChildren<Transform>().Single(x=>x.name.StartsWith("OriginalWorkpiece-dough-"));
                var initialScale=dough.localScale;float delta=0;
                for(int i=0;i<30;i++)
                {
                    game.Advance(1d/30);delta=Mathf.Max(delta,Vector3.Distance(initialScale,dough.localScale));
                    var row=game.PoseFrame.Table("workpieces").Values.Cast<LuaTable>().Single(x=>x.Integer("building")==building&&x.Get("prop")as string=="dough");
                    Assert.That(Vector3.Distance(dough.localPosition,TownValues.Vector(row.Table("position"))),Is.LessThan(1e-6f));
                    Assert.That(dough.parent,Is.EqualTo(view.DetailRoot));
                }
                Assert.That(delta,Is.GreaterThan(.05f),"Original kneading must deform its actual dough prop.");
                game.Authority.Check();
            }
            finally{Object.DestroyImmediate(root);}
        }
        [Test]public void NearbyUnselectedBakeryLoadsItsOwnWorkpiece()
        {
            var root=new GameObject("NearbyBakeryWorkpiece");var game=root.AddComponent<TownSession>();
            game.AutoStart=false;game.BundledReview=true;game.EnableOriginalInterface=true;
            var camera=root.AddComponent<Camera>();var rig=root.AddComponent<TownCameraRig>();rig.Camera=camera;
            rig.DisplaySizeOverride=new Vector2Int(1280,720);camera.aspect=1280f/720;game.CameraRig=rig;
            try
            {
                game.InitializeSynchronously();
                var piece=game.PoseFrame.Table("workpieces").First(x=>((LuaTable)x.Value).Get("prop")as string=="dough");
                long building=((LuaTable)piece.Value).Integer("building");
                var row=(LuaTable)game.PoseFrame.Table("buildings")[building];
                rig.Span=6;rig.Focus=TownValues.Vector(row.Table("position"))+Vector3.up;rig.Apply();
                game.Advance(0);
                Assert.That(game.InterfaceView.Extra.Get("selectedId"),Is.Null);
                var view=root.transform.Find("Building-"+building).GetComponent<TownBuildingView>();
                Assert.That(view.Detailed,Is.True);
                var actual=game.Workpieces.Node((string)piece.Key);
                Assert.That(actual,Is.Not.Null,"A cold, unselected interior must load its visible dough.");
                Assert.That(actual.gameObject.activeInHierarchy,Is.True);
                rig.Span=200;rig.Apply();game.Advance(0);
                Assert.That(actual.gameObject.activeInHierarchy,Is.False);
                game.InspectBuilding(building);
                Assert.That(game.Workpieces.Node((string)piece.Key).gameObject.activeInHierarchy,Is.True);
            }
            finally{Object.DestroyImmediate(root);}
        }
    }
}
