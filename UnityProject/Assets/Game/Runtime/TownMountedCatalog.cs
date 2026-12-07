// SPDX-License-Identifier: AGPL-3.0-only
using System;
using UnityEngine;
namespace MerchantKnights.Runtime
{
 public sealed class TownMountedCatalog:ScriptableObject
 {
  public TownResource[] Animations;
  public string Animation(string path){foreach(var row in Animations)if(row.LegacyPath==path)return row.Resource;throw new InvalidOperationException("Missing original animal gait "+path);}
 }
}
