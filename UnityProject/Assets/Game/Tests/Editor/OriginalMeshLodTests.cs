// SPDX-License-Identifier: AGPL-3.0-only
using System.IO;
using MerchantKnights.Core;
using MerchantKnights.Runtime;
using NUnit.Framework;
using UnityEngine;
namespace MerchantKnights.Tests
{
 public sealed class OriginalMeshLodTests
 {
  [OneTimeSetUp]public void Prepare()=>MerchantKnights.Editor.PrepareDistantActorCatalog.Run();
  [Test]public void NativeThresholdKeepsPreviousLevelAtEqualityAndUsesFullOrthoSpan()
  {
   var b=new Bounds(Vector3.zero,Vector3.one);var distances=new[]{0f,75f};
   Assert.That(OriginalMeshLod.Distance(true,75,999,b),Is.EqualTo(75));
   Assert.That(OriginalMeshLod.Level(75,distances),Is.Zero);Assert.That(OriginalMeshLod.Level(75.001f,distances),Is.EqualTo(1));
   Assert.That(OriginalMeshLod.Distance(true,75,1,b),Is.EqualTo(OriginalMeshLod.Distance(true,75,1000,b)));
   Assert.That(OriginalMeshLod.Distance(false,75,150,b),Is.EqualTo(150));
   Assert.That(OriginalMeshLod.Distance(true,75,1,b,2),Is.EqualTo(37.5f));
  }
  [Test]public void EnabledZeroScaleNodeStillEnlargesOriginalGroupBoundingBox()
  {
   var b=new Bounds(Vector3.zero,Vector3.one*.1f);
   var singleton=OriginalMeshLod.GroupBounds(b,new[]{Matrix4x4.identity},Matrix4x4.identity);
   var zero=Matrix4x4.TRS(new Vector3(100,0,0),Quaternion.identity,Vector3.zero);
   var union=OriginalMeshLod.GroupBounds(b,new[]{Matrix4x4.identity,zero},Matrix4x4.identity);
   Assert.That(union.max.x,Is.EqualTo(100));Assert.That(union.min.x,Is.EqualTo(-.05f).Within(.00001f));
   Assert.That(OriginalMeshLod.Level(OriginalMeshLod.Distance(true,14,1,singleton),new[]{0f,75f}),Is.EqualTo(1));
   Assert.That(OriginalMeshLod.Level(OriginalMeshLod.Distance(true,14,1000,union),new[]{0f,75f}),Is.Zero);
  }
  [Test]public void All83CatalogBoundsMatchOriginalMdlHeaderRatherThanRecalculatedMeshBounds()
  {
   var catalog=Resources.Load<TownDistantActorCatalog>("DistantActors/catalog");Assert.That(catalog,Is.Not.Null);Assert.That(catalog.MeshLodSchema,Is.EqualTo(1));Assert.That(catalog.MeshLodBounds.Length,Is.EqualTo(83));
   foreach(var row in catalog.MeshLodBounds)
   {
    var source=UrhoBinaryAssets.ReadModel(File.ReadAllBytes("Assets/Game/Imported/Legacy/"+row.LegacyPath));
    for(int i=0;i<3;i++){Assert.That(row.Bounds.min[i],Is.EqualTo(source.Bounds[i]).Within(.000001f),row.LegacyPath);Assert.That(row.Bounds.max[i],Is.EqualTo(source.Bounds[i+3]).Within(.000001f),row.LegacyPath);}
   }
  }
  [Test]public void RealOriginalWhetstoneSelectsLod1ThenRevertsWhenSharedGroupEnlarges()
  {
   const string model="tripo-props-models-v1/whetstone/133cb783c267-lod1/whetstone/whetstone.mdl";
   const string material="tripo-props-models-v1/whetstone/133cb783c267-lod1/whetstone/material.xml";
   var catalog=Resources.Load<TownDistantActorCatalog>("DistantActors/catalog");var b=catalog.OriginalBounds(model);var size=b.size;float threshold=75*(size.x+size.y+size.z)/3;
   var root=new GameObject("OriginalMeshLodTest");var cameraRoot=new GameObject("OriginalMeshLodCamera");
   try
   {
    using var vm=new NativeLuaState();vm.Execute(Resources.Load<TextAsset>("LegacyAuthority.lua").text);
    string lua="row={model='"+model+"',materials={{path='"+material+"',parameters={}}},instances={one={enabled=true,position={0,0,0},rotationXYZW={0,0,0,1},scale={1,1,1}}}};return ''";vm.Execute(lua);
    var view=root.AddComponent<TownDistantActorView>();view.Bind(catalog,new TownAssetStore());var camera=cameraRoot.AddComponent<Camera>();camera.orthographic=true;view.LodCamera=camera;
    var first=(LuaTable)ExactSaveCodec.Decode(vm.Execute("return require('platform.Codec').Encode({groups={test=row}},1)")).Data;view.Apply(first);
    camera.orthographicSize=threshold*.49f;view.PrepareForCamera(camera);Assert.That(view.SelectedLod("test",0),Is.Zero);long nearTriangles=view.TrianglesLastCamera;
    camera.orthographicSize=threshold*.51f;view.PrepareForCamera(camera);Assert.That(view.SelectedLod("test",0),Is.EqualTo(1));Assert.That(view.TrianglesLastCamera,Is.LessThan(nearTriangles));
    vm.Execute("row.instances.two={enabled=true,position={100,0,0},rotationXYZW={0,0,0,1},scale={0,0,0}};return ''");
    view.Apply((LuaTable)ExactSaveCodec.Decode(vm.Execute("return require('platform.Codec').Encode({groups={test=row}},1)")).Data);view.PrepareForCamera(camera);
    Assert.That(view.InstanceCount,Is.EqualTo(1));Assert.That(view.SelectedLod("test",0),Is.Zero,"Enabled zero-scale source node must affect group bbox despite drawing no triangles");
   }
   finally{Object.DestroyImmediate(root);Object.DestroyImmediate(cameraRoot);}
  }
 }
}
