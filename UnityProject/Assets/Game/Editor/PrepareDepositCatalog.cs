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
    public static class PrepareDepositCatalog
    {
        public const string ResourcesRoot="Assets/Game/Imported/Resources/Deposits";
        private static string Resource(string path)=>Path.ChangeExtension(path.Substring(path.IndexOf("/Resources/",StringComparison.Ordinal)+11),null).Replace('\\','/');
        public static void Run()
        {
            AssetDatabase.Refresh(ImportAssetOptions.ForceSynchronousImport);
            const string manifest="Assets/Game/Imported/deposit-assets.json";
            var data=JObject.Parse(File.ReadAllText(manifest));Directory.CreateDirectory(ResourcesRoot);
            var converter=new UrhoXmlAssets(UrhoXmlAssets.TownRoot,ResourcesRoot+"/Converted");
            var models=new List<TownResource>();var materials=new List<TownResource>();
            foreach(var file in ((JObject)data["files"]).Properties().OrderBy(x=>x.Name,StringComparer.Ordinal))
            {
                string legacy=file.Name;
                if(legacy.EndsWith(".mdl",StringComparison.Ordinal))
                {
                    var source=AssetDatabase.LoadAssetAtPath<GameObject>(UrhoXmlAssets.TownRoot+"/"+legacy);
                    if(!source)throw new FileNotFoundException("Original geological model failed import: "+legacy);
                    string digest=AssetDigest.Sha(Encoding.UTF8.GetBytes(legacy)).Substring(0,24);
                    string path=ResourcesRoot+"/Models/"+digest+".prefab";Directory.CreateDirectory(Path.GetDirectoryName(path));
                    var instance=(GameObject)PrefabUtility.InstantiatePrefab(source);
                    try{if(!PrefabUtility.SaveAsPrefabAsset(instance,path))throw new InvalidOperationException("Unable to save geological model "+legacy);}
                    finally{UnityEngine.Object.DestroyImmediate(instance);}
                    models.Add(new TownResource{LegacyPath=legacy,Resource=Resource(path)});
                }
                if((string)file.Value["xmlTag"]=="material")
                {
                    var material=converter.Material(legacy);
                    // Original ConstructionView.atlasMaterial replaces the source
                    // PBR technique with DiffNormal, preserving the same maps.
                    if(legacy=="scheme1-v3/shared/Materials/TimberAndStone.xml")
                    {var shader=Shader.Find("MerchantKnights/LegacyConstructionNormal");if(!shader)throw new InvalidOperationException("Original construction DiffNormal shader missing.");material.shader=shader;material.SetFloat("_UseNormal",1);EditorUtility.SetDirty(material);}
                    materials.Add(new TownResource{LegacyPath=legacy,Resource=Resource(AssetDatabase.GetAssetPath(material))});
                }
            }
            foreach(var row in new[]{new[]{"@NoTexture","MerchantKnights/LegacyLit"},new[]{"@NoTextureUnlit","MerchantKnights/LegacyUnlit"}})
            {
                string path=ResourcesRoot+"/"+row[0].Substring(1)+".mat";var material=AssetDatabase.LoadAssetAtPath<Material>(path);
                if(!material){material=new Material(Shader.Find(row[1]));AssetDatabase.CreateAsset(material,path);}
                materials.Add(new TownResource{LegacyPath=row[0],Resource=Resource(path)});
            }
            string catalogPath=ResourcesRoot+"/catalog.asset";var catalog=AssetDatabase.LoadAssetAtPath<TownDepositCatalog>(catalogPath);
            if(!catalog){catalog=ScriptableObject.CreateInstance<TownDepositCatalog>();AssetDatabase.CreateAsset(catalog,catalogPath);}
            catalog.Models=models.ToArray();catalog.Materials=materials.ToArray();catalog.SourceManifestSha256=AssetDigest.Sha(File.ReadAllBytes(manifest));
            EditorUtility.SetDirty(catalog);AssetDatabase.SaveAssets();AssetDatabase.Refresh();
            Debug.Log("DEPOSIT_CATALOG_PASS models="+models.Count+" materials="+materials.Count);
        }
    }
}
