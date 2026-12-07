// SPDX-License-Identifier: AGPL-3.0-only
using System;
using MerchantKnights.Core;
using UnityEngine;
namespace MerchantKnights.Runtime
{
 // Body animation/weapon sockets stay in TownRigView; horses are siblings under
 // the actor anchor. Followers retain the original world-space trail transforms.
 public sealed class TownMountedView:MonoBehaviour
 {
  private TownProductionObjectView objects;private TownMountedCatalog catalog;private TownAssetStore store;
  public void Bind(TownProductionObjectCatalog models,TownMountedCatalog gaits,TownAssetStore assets)
  {
   catalog=gaits;store=assets;objects=gameObject.AddComponent<TownProductionObjectView>();objects.Bind(models,assets);
  }
  private void Graph(string key,LuaTable row,Transform anchor,bool anchored)
  {
   var graph=row.Table("graph");objects.ApplyGraph(key,graph,(string)row.Get("nodeKey"),anchor,anchored,false);
   foreach(var pair in graph)
   {
    var node=(LuaTable)pair.Value;if(!(node.Get("animated")is bool animated)||!animated)continue;
    foreach(var model in objects.FindModels(key,(string)pair.Key))
    {
     var sampler=model.GetComponent<UrhoPoseSampler>();if(!sampler){sampler=model.gameObject.AddComponent<UrhoPoseSampler>();sampler.Bind(model);}
     sampler.ResetBindPose();
     foreach(var entry in node.Table("animations").Values)
     {
      var layer=(LuaTable)entry;var clip=store.Load<UrhoAnimationAsset>(catalog.Animation((string)layer.Get("file")));
      sampler.SetLayerAnimation(clip);sampler.Sample(TownValues.Number(layer.Get("time")));
     }
    }
   }
  }
  public void Apply(LuaTable frame,Func<long,Transform> actorAnchor)
  {
   objects.BeginFrame();
   foreach(var entry in frame.Table("mounts"))
   {
    long id=long.Parse((string)entry.Key,System.Globalization.CultureInfo.InvariantCulture);var anchor=actorAnchor(id);
    if(anchor)Graph("mount:"+entry.Key,(LuaTable)entry.Value,anchor,true);
   }
   foreach(var entry in frame.Table("followers"))Graph("follower:"+entry.Key,(LuaTable)entry.Value,transform,false);
   objects.EndFrame();
  }
  public Transform Node(string bindingKey,string nodeKey)=>objects.FindNode(bindingKey,nodeKey);
 }
}
