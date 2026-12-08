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
 public static class PrepareNightCatalog
 {
  public const string Root="Assets/Game/Imported/Resources/Night";
  private static string Resource(string path)=>Path.ChangeExtension(path.Substring(path.IndexOf("/Resources/",StringComparison.Ordinal)+11),null).Replace('\\','/');
  public static void Run()
  {
   Directory.CreateDirectory(Root);AssetDatabase.Refresh(ImportAssetOptions.ForceSynchronousImport);var data=JObject.Parse(File.ReadAllText("Assets/Game/Imported/night-assets.json"));var converter=new UrhoXmlAssets(UrhoXmlAssets.TownRoot,Root+"/Converted");
   var materials=new List<TownResource>();foreach(var row in ((JObject)data["files"]).Properties())if((string)row.Value["xmlTag"]=="material")
   {
    Material material;if(row.Name=="environment-atmosphere-v1/ValleyRain.xml")
    {
     string path=Root+"/ValleyRain.mat";material=AssetDatabase.LoadAssetAtPath<Material>(path);if(!material){material=new Material(Shader.Find("MerchantKnights/ValleyRain"));AssetDatabase.CreateAsset(material,path);}
     UrhoXmlAssets.ApplyTransparentOrder(material,System.Xml.Linq.XDocument.Load(UrhoXmlAssets.TownRoot+"/"+row.Name).Root);EditorUtility.SetDirty(material);
    }
    else material=converter.Material(row.Name);
    materials.Add(new TownResource{LegacyPath=row.Name,Resource=Resource(AssetDatabase.GetAssetPath(material))});
   }
   var inn=(JObject)data["inn"];string sourcePath=UrhoXmlAssets.TownRoot+"/"+(string)inn["source"];var prefab=AssetDatabase.LoadAssetAtPath<GameObject>(sourcePath);if(!prefab)throw new FileNotFoundException(sourcePath);
   var instance=(GameObject)PrefabUtility.InstantiatePrefab(prefab);
   try
   {
    var imported=instance.GetComponent<UrhoImportedModel>();if(imported.SourceSha256!=(string)inn["sourceSHA256"])throw new InvalidOperationException("Original inn lantern SHA changed");
    if(imported.SourceLodRenderers.Length!=1)throw new InvalidOperationException("Original inn lantern LOD layout changed");
    var sourceRenderer=(MeshRenderer)imported.SourceLodRenderers[0];var sourceMesh=sourceRenderer.GetComponent<MeshFilter>().sharedMesh;
    var indices=((JArray)inn["recordedVariant"]["indices"]).Select(x=>(int)x).ToArray();var ranges=(JArray)inn["recordedVariant"]["ranges"];var renderers=new Renderer[2];
    for(int i=0;i<2;i++)
    {
     var range=ranges[i];int first=(int)range["first"],count=(int)range["count"];var mesh=UnityEngine.Object.Instantiate(sourceMesh);mesh.name="OriginalInnRange"+i;mesh.triangles=indices.Skip(first).Take(count).ToArray();
     string meshPath=Root+"/InnRange"+i+".asset";var old=AssetDatabase.LoadAssetAtPath<Mesh>(meshPath);if(old){EditorUtility.CopySerialized(mesh,old);UnityEngine.Object.DestroyImmediate(mesh);mesh=old;}else AssetDatabase.CreateAsset(mesh,meshPath);
     var renderer=i==0?sourceRenderer:UnityEngine.Object.Instantiate(sourceRenderer,sourceRenderer.transform.parent);renderer.name="Geometry"+i+"_LOD0";renderer.GetComponent<MeshFilter>().sharedMesh=mesh;renderers[i]=renderer;
    }
    imported.SourceLodRenderers=renderers;imported.SourceLodDistances=new[]{0f,0f};string path=Root+"/InnLantern.prefab";PrefabUtility.SaveAsPrefabAsset(instance,path);
    string catalogPath=Root+"/catalog.asset";var catalog=AssetDatabase.LoadAssetAtPath<TownProductionObjectCatalog>(catalogPath);if(!catalog){catalog=ScriptableObject.CreateInstance<TownProductionObjectCatalog>();AssetDatabase.CreateAsset(catalog,catalogPath);}
    catalog.Models=new[]{new TownResource{LegacyPath=(string)inn["modelKey"],Resource=Resource(path)}};catalog.Materials=materials.ToArray();catalog.GeometryMaterials=materials.ToArray();EditorUtility.SetDirty(catalog);
   }
   finally{UnityEngine.Object.DestroyImmediate(instance);}
   AssetDatabase.SaveAssets();AssetDatabase.Refresh();Debug.Log("SOURCE_NIGHT_CATALOG_PASS rain + exact original inn 120/60 index split");
  }
 }
}
