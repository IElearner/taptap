// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using System.Linq;
using MerchantKnights.Core;
using UnityEngine;
namespace MerchantKnights.Runtime
{
 // Separate original event clerk. It is not a simulation unit or an invented worker.
 public sealed class TownMoneyHouseView:MonoBehaviour
 {
  private TownProductionObjectView objects;private TownMoneyHouseCatalog catalog;private TownAssetStore store;private LuaTable current;
  public void Bind(TownMoneyHouseCatalog source,TownAssetStore assets){catalog=source;store=assets;objects=gameObject.AddComponent<TownProductionObjectView>();objects.Bind(source.Objects,assets);}
  public void Apply(LuaTable frame)
  {
   current=frame;objects.BeginFrame();
   foreach(var entry in frame.Table("houses"))
   {
    var row=(LuaTable)entry.Value;if(row.Get("visible")is bool visible&&!visible)continue;string key="money:"+entry.Key;var graph=row.Table("graph");
    objects.ApplyGraph(key,graph,(string)row.Get("nodeKey"),transform,false,false);
    foreach(var part in graph)
    {
     var node=(LuaTable)part.Value;if(!(node.Get("animated")is bool animated)||!animated)continue;
     foreach(var model in objects.FindModels(key,(string)part.Key))
     {
      var sampler=model.GetComponent<UrhoPoseSampler>();if(!sampler){sampler=model.gameObject.AddComponent<UrhoPoseSampler>();sampler.Bind(model);}sampler.ResetBindPose();
      foreach(LuaTable layer in node.Table("animations").Values){var clip=store.Load<UrhoAnimationAsset>(catalog.Animation((string)layer.Get("file")));sampler.SetLayerAnimation(clip);sampler.Sample(TownValues.Number(layer.Get("time")));}
     }
    }
   }
   objects.EndFrame();
  }
  public LuaTable CaptureCargoSockets()
  {
   var result=new LuaTable();if(current==null)return result;
   foreach(var entry in current.Table("houses"))
   {
    var row=(LuaTable)entry.Value;if(!(row.Get("held")is bool held)||!held||(row.Get("visible")is bool visible&&!visible))continue;
    var models=objects.FindModels("money:"+entry.Key,(string)row.Get("actorNodeKey")).ToArray();if(models.Length!=1)throw new InvalidOperationException("Original cashier model not unique");
    var socket=models[0].Bones.Single(b=>b.name=="CargoSocket");Vector3 p=socket.position;Quaternion q=socket.rotation;
    result[entry.Key]=new LuaTable{["position"]=new LuaTable{[1L]=(double)p.x,[2L]=(double)p.y,[3L]=(double)p.z},["rotationXYZW"]=new LuaTable{[1L]=(double)q.x,[2L]=(double)q.y,[3L]=(double)q.z,[4L]=(double)q.w}};
   }
   return result;
  }
  public Transform Node(string house,string node)=>objects.FindNode("money:"+house,node);
  public void ApplyGeometry(byte[] sharedGeometry)=>objects.ApplyGeometry(sharedGeometry);
 }
}
