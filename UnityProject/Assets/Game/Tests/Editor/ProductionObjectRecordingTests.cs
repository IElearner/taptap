// SPDX-License-Identifier: AGPL-3.0-only
using MerchantKnights.Core;
using MerchantKnights.Runtime;
using NUnit.Framework;
using UnityEngine;
namespace MerchantKnights.Tests
{
 public sealed class ProductionObjectRecordingTests
 {
  [OneTimeSetUp]public void Prepare()=>MerchantKnights.Editor.PrepareProductionObjectCatalog.Run();
  private static string Quote(string value)=>"[======["+value+"]======]";
  private static NativeLuaState Open()
  {
   var vm=new NativeLuaState();vm.Execute(Resources.Load<TextAsset>("LegacyAuthority.lua").text);vm.Execute(Resources.Load<TextAsset>("LegacySpatial.lua").text);
   vm.Execute("SDK=(function()\n"+Resources.Load<TextAsset>("LegacyProductionObjects.lua").text+"\nend)();SDK.Configure(cjson.decode("+Quote(Resources.Load<TextAsset>("LegacyProductionObjectsData").text)+"));return ''");return vm;
  }
  [Test]public void OriginalFlourPourChangesTheImportedCargoModelAndKeepsReceivingMaterialInHouseSpace()
  {
   using var vm=Open();
   string result=vm.Execute(@"local M=require('scheme1.ProductionMotion');local O=require('scheme1.ProductionObjectMotion');bank=M.Bank('htBakery')
view={definition={castRecipe={outputs={wtBread=1}}},detail=SDK.CreateNode('BakeryDetail'),detailWarmRefs={},nearLoaded=true,productionActivePieces={}}
SDK.WithSDK(function()local R=require('scheme1.ViewResources');local old=R.Request;R.Request=function(_,kind,path)return SDK.Reference(kind,path)end;assert(O.Warm(view,{},bank));R.Request=old end)
cargo=SDK.CreateProp('flour');actor={visible=true,definition={productionBank=bank},clip=bank.materialPour.clips[1],pose={inView=true,carry='wtFlour',buildingView=view},attachments={{key='cargo',prop='flour',node=cargo}}}
actor.clipTime=bank.clips[actor.clip].duration*.4;SDK.WithSDK(function()O.Update(actor)end)
assert(cargo:GetComponent('StaticModel').model.name==O.Key(bank.materialPour.keys,.4).model);assert(view.productionObjectNodes.ReceivingFlour.enabled)
return require('platform.Codec').Encode({root=cargo.key,graph=SDK.ExportGraph({cargo}),expected=O.Key(bank.materialPour.keys,.4).model},1)");
   var data=(LuaTable)ExactSaveCodec.Decode(result).Data;var root=new GameObject("OriginalFlourCargoAnchor");
   try
   {
    var renderer=root.AddComponent<TownProductionObjectView>();renderer.Bind(Resources.Load<TownProductionObjectCatalog>("ProductionObjects/catalog"),new TownAssetStore());renderer.BeginFrame();renderer.ApplyGraph("cargo",data.Table("graph"),(string)data.Get("root"),root.transform);renderer.EndFrame();
    var source=UnityEditor.AssetDatabase.LoadAssetAtPath<GameObject>(MerchantKnights.Editor.UrhoXmlAssets.TownRoot+"/"+(string)data.Get("expected")).GetComponent<UrhoImportedModel>();
    Assert.That(root.GetComponentInChildren<UrhoImportedModel>().SourceSha256,Is.EqualTo(source.SourceSha256));Assert.That(renderer.BindingCount,Is.EqualTo(1));
    vm.Execute("actor.pose.carry=nil;actor.clipTime=bank.clips[actor.clip].duration*.8;SDK.WithSDK(function()require('scheme1.ProductionObjectMotion').Update(actor)end);assert(not view.productionObjectNodes.ReceivingFlour.enabled);assert(view.productionObjectNodes.SpentFlourCloth.enabled);return ''");
   }
   finally{Object.DestroyImmediate(root);}
  }
  [Test]public void ActualEngineBoxDeclarationConversionPreservesOriginalVertexChannelsAndIndices()
  {
   string source=System.IO.Path.GetFullPath(System.IO.Path.Combine(Application.dataPath,"../../ArtSource/EngineBuiltins/Urho3D-1.7.1/Models/Box.mdl"));var raw=System.IO.File.ReadAllBytes(source);
   var catalog=Resources.Load<TownProductionObjectCatalog>("ProductionObjects/catalog");var model=Resources.Load<GameObject>(catalog.Model("Models/Box.mdl"));var provenance=model.GetComponent<UrhoImportedModel>();
   Assert.That(provenance.SourceSha256,Is.EqualTo("a28fb2bff2fd1fef7e1a7222dfe16cd2599a86bf4fe64ceed792b3c6fc94c6f0"));
   var mesh=model.GetComponentInChildren<MeshFilter>(true).sharedMesh;Assert.That(mesh.vertexCount,Is.EqualTo(24));Assert.That(mesh.triangles.Length,Is.EqualTo(36));
   float F(int at)=>System.BitConverter.ToSingle(raw,at);
   for(int i=0;i<24;i++)
   {
    int at=24+i*52;Assert.That(mesh.vertices[i],Is.EqualTo(new Vector3(F(at),F(at+4),F(at+8))));Assert.That(mesh.normals[i],Is.EqualTo(new Vector3(F(at+12),F(at+16),F(at+20))));
    Assert.That(mesh.colors32[i],Is.EqualTo(new Color32(raw[at+24],raw[at+25],raw[at+26],raw[at+27])));
    Assert.That(mesh.uv[i],Is.EqualTo(new Vector2(F(at+28),provenance.TextureVFlipped?1-F(at+32):F(at+32))));Assert.That(mesh.tangents[i],Is.EqualTo(new Vector4(F(at+36),F(at+40),F(at+44),provenance.TextureVFlipped?-F(at+48):F(at+48))));
   }
   for(int i=0;i<36;i++)Assert.That(mesh.triangles[i],Is.EqualTo((int)System.BitConverter.ToUInt16(raw,1284+i*2)));
   Assert.That(mesh.bounds.min,Is.EqualTo(new Vector3(-.5f,-.5f,-.5f)));Assert.That(mesh.bounds.max,Is.EqualTo(new Vector3(.5f,.5f,.5f)));
  }
  [Test]public void SharedAttachmentUsesOriginalNodeAndDoesNotRemoveParkedObjectWhenReleased()
  {
   using var vm=Open();string result=vm.Execute(@"local bank=require('scheme1.ProductionMotion').Bank('htVineyard');local motion=bank.toolModelMotion;local room=SDK.CreateNode('Room');local shears=SDK.CreateProp(motion.prop,room);local key=shears.key
local actor={definition={productionBank=bank},clip=motion.clip,clipTime=bank.clips[motion.clip].duration*.5};local pose={visible=true,mode='work'}
SDK.Actor(actor,pose,{tool1={prop=motion.prop,socket=motion.socket,SourceNodeKey=key}},17)
assert(actor.objectAttachmentNodes.tool1==shears and shears.key==key)
pose.mode='rest';SDK.Actor(actor,pose,{},17);assert(SDK.FindNode(key)==shears and shears.parent==room and not shears.removed)
for _,part in ipairs(shears:GetComponents('StaticModel',true))do assert(part.model.name==motion.restoreModel)end
return 'shared-source-node-preserved'");Assert.That(result,Is.EqualTo("shared-source-node-preserved"));
  }
 }
}
