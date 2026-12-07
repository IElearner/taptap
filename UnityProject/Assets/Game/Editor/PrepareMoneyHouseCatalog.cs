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
 public static class PrepareMoneyHouseCatalog
 {
  public const string Root="Assets/Game/Imported/Resources/MoneyHouse";
  private static string Resource(string path)=>Path.ChangeExtension(path.Substring(path.IndexOf("/Resources/",StringComparison.Ordinal)+11),null).Replace('\\','/');
  public static void Run()
  {
   AssetDatabase.Refresh(ImportAssetOptions.ForceSynchronousImport);const string manifest="Assets/Game/Imported/money-house-assets.json";
   var data=JObject.Parse(File.ReadAllText(manifest));Directory.CreateDirectory(Root);var converter=new UrhoXmlAssets(UrhoXmlAssets.TownRoot,Root+"/Converted");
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
     var material=converter.Material(name);var resource=new TownResource{LegacyPath=name,Resource=Resource(AssetDatabase.GetAssetPath(material))};materials.Add(resource);
     if(name=="scheme1-v3/shared/Materials/TimberAndStone.xml")
     {
      string atlasPath=Root+"/ConstructionAtlas.mat";var atlas=AssetDatabase.LoadAssetAtPath<Material>(atlasPath);if(!atlas){atlas=new Material(material);AssetDatabase.CreateAsset(atlas,atlasPath);}else atlas.CopyPropertiesFromMaterial(material);
      atlas.shader=Shader.Find("MerchantKnights/LegacyConstructionNormal");atlas.SetFloat("_UseNormal",1);EditorUtility.SetDirty(atlas);geometryMaterials.Add(new TownResource{LegacyPath=name,Resource=Resource(atlasPath)});
     }
     else geometryMaterials.Add(resource);
    }
   }
   foreach(var row in new[]{new[]{"@NoTexture","MerchantKnights/LegacyLit"},new[]{"@NoTextureUnlit","MerchantKnights/LegacyUnlit"},new[]{"@PbrNoTexture","MerchantKnights/LegacyPbr"}})
   {
    string path=Root+"/"+row[0].Substring(1)+".mat";var material=AssetDatabase.LoadAssetAtPath<Material>(path);if(!material){material=new Material(Shader.Find(row[1]));AssetDatabase.CreateAsset(material,path);}var resource=new TownResource{LegacyPath=row[0],Resource=Resource(path)};materials.Add(resource);geometryMaterials.Add(resource);
   }
   string catalogPath=Root+"/objects.asset";var catalog=AssetDatabase.LoadAssetAtPath<TownProductionObjectCatalog>(catalogPath);if(!catalog){catalog=ScriptableObject.CreateInstance<TownProductionObjectCatalog>();AssetDatabase.CreateAsset(catalog,catalogPath);}
   catalog.Models=models.ToArray();catalog.Materials=materials.ToArray();catalog.GeometryMaterials=geometryMaterials.ToArray();catalog.SourceManifestSha256=AssetDigest.Sha(File.ReadAllBytes(manifest));EditorUtility.SetDirty(catalog);AssetDatabase.SaveAssets();AssetDatabase.Refresh();
   var animations=new List<TownResource>();foreach(var row in ((JObject)data["animations"]).Properties())
   {
    var source=AssetDatabase.LoadAssetAtPath<UrhoAnimationAsset>(UrhoXmlAssets.TownRoot+"/"+row.Name);if(!source||source.SourceSha256!=(string)row.Value["sha256"])throw new InvalidOperationException("Original cashier animation provenance "+row.Name);
    string token=AssetDigest.Sha(Encoding.UTF8.GetBytes(row.Name)).Substring(0,24),path=Root+"/Animations/"+token+".asset";Directory.CreateDirectory(Path.GetDirectoryName(path));var target=AssetDatabase.LoadAssetAtPath<UrhoAnimationAsset>(path);
    if(!target){target=UnityEngine.Object.Instantiate(source);AssetDatabase.CreateAsset(target,path);}else EditorUtility.CopySerialized(source,target);animations.Add(new TownResource{LegacyPath=row.Name,Resource=Resource(path)});
   }
   string servicePath=Root+"/catalog.asset";var service=AssetDatabase.LoadAssetAtPath<TownMoneyHouseCatalog>(servicePath);if(!service){service=ScriptableObject.CreateInstance<TownMoneyHouseCatalog>();AssetDatabase.CreateAsset(service,servicePath);}service.Objects=catalog;service.Animations=animations.ToArray();EditorUtility.SetDirty(service);AssetDatabase.SaveAssets();AssetDatabase.Refresh();
   Debug.Log("SOURCE_MONEY_HOUSE_CATALOG_PASS models="+models.Count+" animations="+animations.Count);
  }
 }
}
