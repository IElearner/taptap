// SPDX-License-Identifier: AGPL-3.0-only
using UnityEngine;
namespace MerchantKnights.Runtime
{
 public sealed class TownMeadowCatalog:ScriptableObject
 {
  public TownResource[] Materials;
  public string SourceManifestSha256;
 }
}
