// SPDX-License-Identifier: AGPL-3.0-only
using MerchantKnights.Core;
using UnityEngine;
namespace MerchantKnights.Runtime
{
 public sealed class TownMeadowView:MonoBehaviour
 {
  private TownTerrainView surface;private TownAssetCatalog geometryCatalog;
  public int VertexCount=>surface?surface.VertexCount:0;
  public int ChunkCount=>surface?surface.ChunkCount:0;
  public void Bind(TownMeadowCatalog catalog,TownAssetStore store)
  {
   // Resolve all three real materials (and serialized texture dependencies)
   // before the local synchronous resource recorder reports them available.
   foreach(var row in catalog.Materials)
   {
    var material=store.Load<Material>(row.Resource);
    if(material.mainTexture){material.mainTexture.anisoLevel=8;material.mainTexture.filterMode=FilterMode.Trilinear;}
   }
   geometryCatalog=ScriptableObject.CreateInstance<TownAssetCatalog>();geometryCatalog.Materials=catalog.Materials;
   surface=gameObject.AddComponent<TownTerrainView>();surface.RemoveDisabledChunks=true;surface.Bind(geometryCatalog,store);
  }
  public void Apply(LuaTable frame,byte[] geometry)
  {
   surface.Apply(geometry);surface.ApplySourceParameters(frame.Table("materials"));
  }
  public void ApplySourceParameters(LuaTable originalAtmosphereMaterials)=>surface.ApplySourceParameters(originalAtmosphereMaterials);
  private void OnDestroy(){if(geometryCatalog){if(Application.isPlaying)Destroy(geometryCatalog);else DestroyImmediate(geometryCatalog);}}
 }
}
