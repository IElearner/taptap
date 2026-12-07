// SPDX-License-Identifier: AGPL-3.0-only
using MerchantKnights.Core;
using UnityEngine;
namespace MerchantKnights.Runtime
{
 // Capture after source pose/layers, attachments, workpiece/tools and machines.
 // The original Lua modules alone decide candidates, phases, contacts and budgets.
 public sealed class TownSourceEffects:MonoBehaviour
 {
  private TownProductionObjectView objects;
  private static LuaTable V(Vector3 v)=>new LuaTable{[1L]=(double)v.x,[2L]=(double)v.y,[3L]=(double)v.z};
  private static LuaTable Q(Quaternion q)=>new LuaTable{[1L]=(double)q.x,[2L]=(double)q.y,[3L]=(double)q.z,[4L]=(double)q.w};
  private static LuaTable World(Transform t)=>new LuaTable{["position"]=V(t.position),["rotationXYZW"]=Q(t.rotation),["scale"]=V(t.lossyScale)};
  public static LuaTable Capture(TownRigView rig,LuaTable row)
  {
   string mode=row.Get("mode")as string;
   if(!rig.gameObject.activeInHierarchy||(mode!="work"&&mode!="placeMaterial"&&mode!="nurseryCare"))return null;
   var attachments=new LuaTable();
   if(row.Table("animation").Get("attachments")is LuaTable records)foreach(var entry in records)
   {
    var descriptor=(LuaTable)entry.Value;if(!(descriptor.Get("socket")is string))continue;var node=rig.AttachmentNode((string)entry.Key);if(!node)continue;
    var frame=World(node);frame["prop"]=descriptor.Get("prop");frame["socket"]=descriptor.Get("socket");frame["enabled"]=node.gameObject.activeInHierarchy;attachments[entry.Key]=frame;
   }
   var bones=new LuaTable();
   foreach(var bone in rig.GetComponent<UrhoImportedModel>().Bones)
    if(bone.name=="mixamorig:RightHandMiddle2"||bone.name=="RightHandMiddle2"||bone.name=="ToolSocketL")bones[bone.name]=World(bone);
   return new LuaTable{["root"]=World(rig.transform),["attachments"]=attachments,["bones"]=bones,["visible"]=true};
  }
  public void Bind(TownProductionObjectCatalog catalog,TownAssetStore store){objects=gameObject.AddComponent<TownProductionObjectView>();objects.Bind(catalog,store);}
  public void Apply(LuaTable frame)
  {
   objects.BeginFrame();objects.ApplyGraph("source-effects",frame.Table("graph"),(string)frame.Get("nodeKey"),transform,false,false);objects.EndFrame();
  }
 }
}
