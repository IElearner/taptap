// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using UnityEngine;
namespace MerchantKnights.Runtime
{
 public sealed class TownDistantActorCatalog:ScriptableObject
 {
  public TownResource[] Models,Materials;public string SourceManifestSha256;
  private Dictionary<string,string> models,materials;
  private static Dictionary<string,string> Index(TownResource[] rows){var result=new Dictionary<string,string>();foreach(var row in rows)result.Add(row.LegacyPath,row.Resource);return result;}
  public string Model(string path){models??=Index(Models);return models.TryGetValue(path,out var value)?value:throw new InvalidOperationException("Missing original distant model "+path);}
  public string Material(string path){materials??=Index(Materials);return materials.TryGetValue(path,out var value)?value:throw new InvalidOperationException("Missing original distant material "+path);}
 }
}
