// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using MerchantKnights.Core;
using UnityEngine;
namespace MerchantKnights.Runtime
{
 // State retention and engine-time weights come from original_pose_transition.lua.
 // Preserve its ordered list: Urho applies states sequentially from the bind pose;
 // it does not normalize equal-layer weights into a conventional crossfade.
 public static class OriginalPoseTransition
 {
  public static void Sample(UrhoPoseSampler sampler,LuaTable layers,TownAssetCatalog catalog,TownAssetStore store)
   =>Sample(sampler,layers,file=>store.Get<UrhoAnimationAsset>(catalog.Animation(file)));
  public static void Sample(UrhoPoseSampler sampler,LuaTable layers,Func<string,UrhoAnimationAsset> resolve)
  {
   sampler.ResetBindPose();
   for(long i=1;i<=layers.Count;i++)
   {
    var layer=(LuaTable)layers[i];float weight=layer.Get("weight")==null?1:TownValues.Number(layer.Get("weight"));
    if(Mathf.Abs(weight)<=.000001f)continue; // AnimationState::ApplyToModel Equals(finalWeight,0)
    var clip=resolve((string)layer.Get("file"));if(!clip)continue;
    var excluded=new HashSet<string>();foreach(var entry in layer.Table("excluded"))if(entry.Value is bool skip&&skip)excluded.Add((string)entry.Key);
    sampler.SetLayerAnimation(clip);sampler.SampleLayer(TownValues.Number(layer.Get("time")),weight,excluded);
   }
  }
 }
}
