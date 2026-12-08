// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Linq;
using MerchantKnights.Core;
using UnityEngine;
namespace MerchantKnights.Runtime
{
 // Batch Capture results after TownRigView.Apply. The Lua recorder runs the
 // original Skinned.Attach/FishingLine.Update with these actual final frames.
 public static class TownActorLines
 {
  public static bool CaptureDiagnostics;
  private static LuaTable diagnosticFrame;
  public static string Diagnostic(long id)
  {
   if(!CaptureDiagnostics||diagnosticFrame==null)return null;
   string key=id.ToString(System.Globalization.CultureInfo.InvariantCulture);
   return ExactSaveCodec.Encode(new LuaTable{["extras"]=diagnosticFrame.Table("extras").Get(key),["attachments"]=diagnosticFrame.Table("attachments").Get(key)});
  }
  private static LuaTable V(Vector3 v)=>new LuaTable{[1L]=(double)v.x,[2L]=(double)v.y,[3L]=(double)v.z};
  private static LuaTable Q(Quaternion q)=>new LuaTable{[1L]=(double)q.x,[2L]=(double)q.y,[3L]=(double)q.z,[4L]=(double)q.w};
  private static LuaTable World(Transform t)=>new LuaTable{["position"]=V(t.position),["rotationXYZW"]=Q(t.rotation),["scale"]=V(t.lossyScale)};
  public static LuaTable Capture(TownRigView rig,LuaTable row)
  {
   if(!rig.gameObject.activeInHierarchy)return null;
   var selected=new LuaTable();
   if(row.Table("animation").Get("attachments")is LuaTable records)foreach(var entry in records)
   {
    var descriptor=(LuaTable)entry.Value;string prop=descriptor.Get("prop")as string;if(prop!="bow"&&prop!="fishingrod")continue;
    var node=rig.AttachmentNode((string)entry.Key);if(!node)continue;
    var frame=World(node);frame["prop"]=prop;frame["enabled"]=node.gameObject.activeInHierarchy;selected[entry.Key]=frame;
   }
   if(selected.Count==0)return null;
   var result=new LuaTable{["attachments"]=selected};
   var bone=rig.GetComponent<UrhoImportedModel>().Bones.FirstOrDefault(b=>b.name=="ToolSocketR");if(bone)result["ToolSocketR"]=World(bone);
   return result;
  }
  // Reuse the same ProductionObjects instance/binding keys already used by the
  // actor pass, so a source body replacement has exactly one visible owner.
  public static void Apply(LuaTable frame,TownProductionObjectView objects,Func<long,TownRigView> actor,Transform world)
  {
   if(CaptureDiagnostics)diagnosticFrame=frame;
   foreach(var entry in frame.Table("extras"))
   {
    var row=(LuaTable)entry.Value;objects.ApplyGraph("actorlines:"+entry.Key,row.Table("graph"),(string)row.Get("nodeKey"),world,false,false);
   }
   foreach(var entry in frame.Table("attachments"))
   {
    long id=long.Parse((string)entry.Key,System.Globalization.CultureInfo.InvariantCulture);var rig=actor(id);if(!rig)continue;
    foreach(var part in (LuaTable)entry.Value)
    {
     var row=(LuaTable)part.Value;objects.ApplyGraph("attachment:"+id+":"+part.Key,row.Table("graph"),(string)row.Get("nodeKey"),rig.AttachmentNode((string)part.Key));
    }
   }
  }
 }
}
