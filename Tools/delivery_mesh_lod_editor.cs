// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;
using MerchantKnights.Runtime;
using Newtonsoft.Json.Linq;
using UnityEditor;
using UnityEngine;
namespace MerchantKnights.Editor
{
 public static class PrepareDistantActorCatalog
 {
  public const string Root="Assets/Game/Imported/Resources/DistantActors";
  private static string Resource(string path)=>Path.ChangeExtension(path.Substring(path.IndexOf("/Resources/",StringComparison.Ordinal)+11),null).Replace('\\','/');
  private static bool ReusableModel(GameObject existing,GameObject source,string expectedSha)
  {
   if(!existing||!source)return false;
   var provenance=existing.GetComponent<UrhoImportedModel>();var original=source.GetComponent<UrhoImportedModel>();
   if(!provenance||!original||provenance.SourceSha256!=expectedSha||original.SourceSha256!=expectedSha)return false;
   // Saved models are prefab variants: an inherited SHA alone is insufficient.
   // Verify their actual source and forbid mesh/renderer/provenance overrides.
   if(PrefabUtility.GetCorrespondingObjectFromSource(existing)!=source)return false;
   foreach(var change in PrefabUtility.GetPropertyModifications(existing)??Array.Empty<PropertyModification>())
   {
    if(change.target==source&&change.propertyPath=="m_Name")continue;
    if(change.target==source.transform&&(change.propertyPath.StartsWith("m_LocalPosition.",StringComparison.Ordinal)||change.propertyPath.StartsWith("m_LocalRotation.",StringComparison.Ordinal)||change.propertyPath.StartsWith("m_LocalEulerAnglesHint.",StringComparison.Ordinal)))continue;
    return false;
   }
   return existing.transform.localPosition==Vector3.zero&&existing.transform.localRotation==Quaternion.identity&&existing.transform.localScale==Vector3.one;
  }
  public static void Run()
  {
   AssetDatabase.Refresh(ImportAssetOptions.ForceSynchronousImport);const string manifest="Assets/Game/Imported/distant-actor-assets.json";
   var data=JObject.Parse(File.ReadAllText(manifest));Directory.CreateDirectory(Root);var converter=new UrhoXmlAssets(UrhoXmlAssets.TownRoot,Root+"/Converted");
   string manifestHash=AssetDigest.Sha(File.ReadAllBytes(manifest));
   var prepared=AssetDatabase.LoadAssetAtPath<TownDistantActorCatalog>(Root+"/catalog.asset");
   if(prepared&&prepared.SourceManifestSha256==manifestHash&&prepared.MeshLodSchema==1&&prepared.Models.Length==((JObject)data["files"]).Properties().Count(x=>x.Name.EndsWith(".mdl",StringComparison.Ordinal))
      &&prepared.Models.All(x=>File.Exists("Assets/Game/Imported/Resources/"+x.Resource+".prefab"))
      &&prepared.Materials.All(x=>File.Exists("Assets/Game/Imported/Resources/"+x.Resource+".mat")))
   {Debug.Log("DISTANT_ACTOR_CATALOG_REUSED models="+prepared.Models.Length);return;}
   int reusedModels=0,rebuiltModels=0;var models=new List<TownResource>();var materials=new List<TownResource>();var geometryMaterials=new List<TownResource>();
   foreach(var row in ((JObject)data["files"]).Properties().OrderBy(x=>x.Name,StringComparer.Ordinal))
   {
    string name=row.Name;
    if(name.EndsWith(".mdl",StringComparison.Ordinal))
    {
     var source=AssetDatabase.LoadAssetAtPath<GameObject>(UrhoXmlAssets.TownRoot+"/"+name);if(!source)throw new FileNotFoundException("Missing original SDK model "+name);
     string path=Root+"/Models/"+AssetDigest.Sha(Encoding.UTF8.GetBytes(name)).Substring(0,24)+".prefab";
     var existing=AssetDatabase.LoadAssetAtPath<GameObject>(path);
     if(ReusableModel(existing,source,(string)row.Value["sha256"]))reusedModels++;
     else
     {
      Directory.CreateDirectory(Path.GetDirectoryName(path));var instance=(GameObject)PrefabUtility.InstantiatePrefab(source);
      try{if(!PrefabUtility.SaveAsPrefabAsset(instance,path))throw new InvalidOperationException("Unable to convert original SDK model "+name);}finally{UnityEngine.Object.DestroyImmediate(instance);}rebuiltModels++;
     }
     models.Add(new TownResource{LegacyPath=name,Resource=Resource(path)});
    }
    if((string)row.Value["xmlTag"]=="material")
    {
     var material=converter.Material(name);material.enableInstancing=true;EditorUtility.SetDirty(material);var resource=new TownResource{LegacyPath=name,Resource=Resource(AssetDatabase.GetAssetPath(material))};materials.Add(resource);

    }
   }
   string catalogPath=Root+"/catalog.asset";var catalog=AssetDatabase.LoadAssetAtPath<TownDistantActorCatalog>(catalogPath);if(!catalog){catalog=ScriptableObject.CreateInstance<TownDistantActorCatalog>();AssetDatabase.CreateAsset(catalog,catalogPath);}
   var bounds=(JObject)data["meshLodBounds"]??throw new InvalidDataException("Regenerate original distant manifest: meshLodBounds missing");
   catalog.MeshLodBounds=bounds.Properties().OrderBy(x=>x.Name,StringComparer.Ordinal).Select(x=>{var v=x.Value.ToObject<float[]>();if(v.Length!=6)throw new InvalidDataException("Invalid source bounds "+x.Name);var b=new Bounds();b.SetMinMax(new Vector3(v[0],v[1],v[2]),new Vector3(v[3],v[4],v[5]));return new TownDistantMeshBounds{LegacyPath=x.Name,Bounds=b};}).ToArray();catalog.MeshLodSchema=1;
   catalog.Models=models.ToArray();catalog.Materials=materials.ToArray();catalog.SourceManifestSha256=AssetDigest.Sha(File.ReadAllBytes(manifest));EditorUtility.SetDirty(catalog);AssetDatabase.SaveAssets();AssetDatabase.Refresh();
   Debug.Log("DISTANT_ACTOR_CATALOG_PASS models="+models.Count+" materials="+materials.Count+" reusedModels="+reusedModels+" rebuiltModels="+rebuiltModels);
  }
 }
}
