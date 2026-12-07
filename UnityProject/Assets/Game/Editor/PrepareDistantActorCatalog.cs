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
  public static void Run()
  {
   AssetDatabase.Refresh(ImportAssetOptions.ForceSynchronousImport);const string manifest="Assets/Game/Imported/distant-actor-assets.json";
   var data=JObject.Parse(File.ReadAllText(manifest));Directory.CreateDirectory(Root);var converter=new UrhoXmlAssets(UrhoXmlAssets.TownRoot,Root+"/Converted");
   string manifestHash=AssetDigest.Sha(File.ReadAllBytes(manifest));
   var prepared=AssetDatabase.LoadAssetAtPath<TownDistantActorCatalog>(Root+"/catalog.asset");
   if(prepared&&prepared.SourceManifestSha256==manifestHash&&prepared.Models.Length==((JObject)data["files"]).Properties().Count(x=>x.Name.EndsWith(".mdl",StringComparison.Ordinal))
      &&prepared.Models.All(x=>File.Exists("Assets/Game/Imported/Resources/"+x.Resource+".prefab"))
      &&prepared.Materials.All(x=>File.Exists("Assets/Game/Imported/Resources/"+x.Resource+".mat")))
   {Debug.Log("DISTANT_ACTOR_CATALOG_REUSED models="+prepared.Models.Length);return;}
   var models=new List<TownResource>();var materials=new List<TownResource>();var geometryMaterials=new List<TownResource>();
   foreach(var row in ((JObject)data["files"]).Properties().OrderBy(x=>x.Name,StringComparer.Ordinal))
   {
    string name=row.Name;
    if(name.EndsWith(".mdl",StringComparison.Ordinal))
    {
     var source=AssetDatabase.LoadAssetAtPath<GameObject>(UrhoXmlAssets.TownRoot+"/"+name);if(!source)throw new FileNotFoundException("Missing original SDK model "+name);
     string path=Root+"/Models/"+AssetDigest.Sha(Encoding.UTF8.GetBytes(name)).Substring(0,24)+".prefab";Directory.CreateDirectory(Path.GetDirectoryName(path));var instance=(GameObject)PrefabUtility.InstantiatePrefab(source);
     try{if(!PrefabUtility.SaveAsPrefabAsset(instance,path))throw new InvalidOperationException("Unable to convert original SDK model "+name);}finally{UnityEngine.Object.DestroyImmediate(instance);}
     models.Add(new TownResource{LegacyPath=name,Resource=Resource(path)});
    }
    if((string)row.Value["xmlTag"]=="material")
    {
     var material=converter.Material(name);material.enableInstancing=true;EditorUtility.SetDirty(material);var resource=new TownResource{LegacyPath=name,Resource=Resource(AssetDatabase.GetAssetPath(material))};materials.Add(resource);

    }
   }
   string catalogPath=Root+"/catalog.asset";var catalog=AssetDatabase.LoadAssetAtPath<TownDistantActorCatalog>(catalogPath);if(!catalog){catalog=ScriptableObject.CreateInstance<TownDistantActorCatalog>();AssetDatabase.CreateAsset(catalog,catalogPath);}
   catalog.Models=models.ToArray();catalog.Materials=materials.ToArray();catalog.SourceManifestSha256=AssetDigest.Sha(File.ReadAllBytes(manifest));EditorUtility.SetDirty(catalog);AssetDatabase.SaveAssets();AssetDatabase.Refresh();
   Debug.Log("DISTANT_ACTOR_CATALOG_PASS models="+models.Count+" materials="+materials.Count);
  }
 }
}
