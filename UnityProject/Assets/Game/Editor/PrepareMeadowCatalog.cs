// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;
using System.Xml.Linq;
using MerchantKnights.Runtime;
using Newtonsoft.Json.Linq;
using UnityEditor;
using UnityEngine;
namespace MerchantKnights.Editor
{
 public static class PrepareMeadowCatalog
 {
  const string Root="Assets/Game/Imported/Resources/Meadow";
  static string Digest(byte[] bytes){using(var hash=System.Security.Cryptography.SHA256.Create())return BitConverter.ToString(hash.ComputeHash(bytes)).Replace("-","").ToLowerInvariant();}
  static string Resource(string path)=>Path.ChangeExtension(path.Substring(path.IndexOf("/Resources/",StringComparison.Ordinal)+11),null).Replace('\\','/');
  public static void Run()
  {
   AssetDatabase.Refresh(ImportAssetOptions.ForceSynchronousImport);Directory.CreateDirectory(Root);
   string manifest="Assets/Game/Imported/meadow-assets.json";var data=JObject.Parse(File.ReadAllText(manifest));var rows=new List<TownResource>();var converter=new UrhoXmlAssets(UrhoXmlAssets.TownRoot,Root+"/Converted");
   foreach(string source in ((JArray)data["materials"]).Select(x=>(string)x))
   {
    var xml=XDocument.Load(UrhoXmlAssets.TownRoot+"/"+source).Root;Material material;
    if(xml.Element("surfaceshader")!=null)
    {
     string shaderSource=(string)xml.Element("surfaceshader").Attribute("name");
     string shaderName=shaderSource=="Shaders/BLGL/MeadowTufts.shader"?"MerchantKnights/OriginalMeadowTufts":shaderSource=="river-meadow-v2/MeadowPlants.shader"?"MerchantKnights/OriginalMeadowPlants":throw new NotSupportedException("Unported source meadow shader "+shaderSource);
     var shader=Shader.Find(shaderName);if(!shader||!shader.isSupported)throw new InvalidOperationException("Missing original meadow shader "+shaderName);
     string target=Root+"/"+Digest(Encoding.UTF8.GetBytes(source)).Substring(0,24)+".mat";material=AssetDatabase.LoadAssetAtPath<Material>(target);if(!material){material=new Material(shader);AssetDatabase.CreateAsset(material,target);}else material.shader=shader;
     var texture=xml.Element("surfacetexture");string texturePath=UrhoXmlAssets.TownRoot+"/"+(string)texture.Attribute("texture");var image=AssetDatabase.LoadAssetAtPath<Texture2D>(texturePath);if(!image)throw new FileNotFoundException("Missing original meadow texture "+texturePath);material.SetTexture("_MainTex",image);
     if(material.HasProperty("_grass_light"))material.SetVector("_grass_light",Vector4.one);if(material.HasProperty("_meadow_light"))material.SetVector("_meadow_light",Vector4.one);if(material.HasProperty("_distance_fade"))material.SetFloat("_distance_fade",1);UrhoXmlAssets.ApplyTransparentOrder(material,xml);EditorUtility.SetDirty(material);
    }
    else material=converter.Material(source);
    rows.Add(new TownResource{LegacyPath=source,Resource=Resource(AssetDatabase.GetAssetPath(material))});
   }
   string output=Root+"/catalog.asset";var catalog=AssetDatabase.LoadAssetAtPath<TownMeadowCatalog>(output);if(!catalog){catalog=ScriptableObject.CreateInstance<TownMeadowCatalog>();AssetDatabase.CreateAsset(catalog,output);}catalog.Materials=rows.ToArray();catalog.SourceManifestSha256=Digest(File.ReadAllBytes(manifest));EditorUtility.SetDirty(catalog);AssetDatabase.SaveAssets();AssetDatabase.Refresh();Debug.Log("ORIGINAL_MEADOW_CATALOG_PASS materials="+rows.Count);
  }
 }
}
