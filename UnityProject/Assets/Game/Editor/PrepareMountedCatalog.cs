// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using System.IO;
using System.Text;
using MerchantKnights.Runtime;
using Newtonsoft.Json.Linq;
using UnityEditor;
using UnityEngine;
namespace MerchantKnights.Editor
{
 public static class PrepareMountedCatalog
 {
  public static void Run()
  {
   const string root="Assets/Game/Imported/Resources/Mounted";Directory.CreateDirectory(root);AssetDatabase.Refresh(ImportAssetOptions.ForceSynchronousImport);
   var rows=new List<TownResource>();var manifest=JObject.Parse(File.ReadAllText("Assets/Game/Imported/mounted-animations.json"));
   foreach(var row in ((JObject)manifest["animations"]).Properties())
   {
    string sourcePath=UrhoXmlAssets.TownRoot+"/"+row.Name;var source=AssetDatabase.LoadAssetAtPath<UrhoAnimationAsset>(sourcePath);
    if(!source||source.SourceSha256!=(string)row.Value["sha256"])throw new InvalidOperationException("Original mounted gait provenance mismatch "+row.Name);
    string token=AssetDigest.Sha(Encoding.UTF8.GetBytes(row.Name)).Substring(0,24),path=root+"/"+token+".asset";
    var target=AssetDatabase.LoadAssetAtPath<UrhoAnimationAsset>(path);
    if(!target){target=UnityEngine.Object.Instantiate(source);AssetDatabase.CreateAsset(target,path);}else EditorUtility.CopySerialized(source,target);
    rows.Add(new TownResource{LegacyPath=row.Name,Resource="Mounted/"+token});
   }
   string catalogPath=root+"/catalog.asset";var catalog=AssetDatabase.LoadAssetAtPath<TownMountedCatalog>(catalogPath);
   if(!catalog){catalog=ScriptableObject.CreateInstance<TownMountedCatalog>();AssetDatabase.CreateAsset(catalog,catalogPath);}
   catalog.Animations=rows.ToArray();EditorUtility.SetDirty(catalog);AssetDatabase.SaveAssets();Debug.Log("MOUNTED_CATALOG_PASS gaits="+rows.Count);
  }
 }
}
