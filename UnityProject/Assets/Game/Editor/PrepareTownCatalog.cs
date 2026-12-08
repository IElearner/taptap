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
    public static class PrepareTownCatalog
    {
        public const string ResourcesRoot="Assets/Game/Imported/Resources/Town";
        private static string preparedManifest;
        private static string ResourcePath(string path)=>Path.ChangeExtension(path.Substring(path.IndexOf("/Resources/",StringComparison.Ordinal)+11),null).Replace('\\','/');
        private static string Digest(string value)=>AssetDigest.Sha(Encoding.UTF8.GetBytes(value)).Substring(0,24);
        public static void Run()
        {
            AssetDatabase.Refresh(ImportAssetOptions.ForceSynchronousImport);
            string file="Assets/Game/Imported/town-assets.json";
            string manifest=AssetDigest.Sha(File.ReadAllBytes(file));
            if(preparedManifest==manifest&&AssetDatabase.LoadAssetAtPath<TownAssetCatalog>(ResourcesRoot+"/catalog.asset"))return;
            PrepareDepositCatalog.Run();
            PrepareProductionObjectCatalog.Run();
            PrepareMountedCatalog.Run();PrepareDistantActorCatalog.Run();
            PrepareSourceEffectsCatalog.Run();
            PrepareNightCatalog.Run();
            PrepareMoneyHouseCatalog.Run();PrepareLegacyVisualPostProcess.Run();
            PrepareLegacyVisualIbl.Run();
            PrepareMeadowCatalog.Run();
            var data=JObject.Parse(File.ReadAllText(file));
            Directory.CreateDirectory(ResourcesRoot);
            var converter=new UrhoXmlAssets(UrhoXmlAssets.TownRoot,ResourcesRoot+"/Converted");
            var modelCache=new Dictionary<string,string>();
            string Model(JToken row)
            {
                string model=(string)row["model"];string[] materials=row["materials"].Values<string>().ToArray();
                string identity=model+"\n"+string.Join("\n",materials);
                if(modelCache.TryGetValue(identity,out string cached))return cached;
                var source=AssetDatabase.LoadAssetAtPath<GameObject>(UrhoXmlAssets.TownRoot+"/"+model);
                if(!source)throw new FileNotFoundException("Adopted model failed import: "+model);
                var instance=(GameObject)PrefabUtility.InstantiatePrefab(source);
                try
                {
                    converter.AssignMaterials(instance,materials);
                    string path=ResourcesRoot+"/Models/"+Digest(identity)+"/"+source.name+".prefab";
                    Directory.CreateDirectory(Path.GetDirectoryName(path));
                    if(!PrefabUtility.SaveAsPrefabAsset(instance,path))throw new InvalidOperationException("Unable to save model "+model);
                    string resource=ResourcePath(path);modelCache.Add(identity,resource);return resource;
                }
                finally{UnityEngine.Object.DestroyImmediate(instance);}
            }
            var buildings=new List<TownBuildingAsset>();
            foreach(var row in data["buildings"])
            {
                converter.ModelOverrides=((JObject)row["interiorReplacements"]).Properties().ToDictionary(x=>x.Name,x=>(string)x.Value);
                string interior=AssetDatabase.GetAssetPath(converter.Prefab((string)row["prefab"]));converter.ModelOverrides=null;
                var variants=new List<TownBuildingInterior>();
                converter.ModelOverrides=((JObject)row["interiorReplacements"]).Properties().ToDictionary(x=>x.Name,x=>(string)x.Value);
                foreach(var variant in row["interiors"])
                    variants.Add(new TownBuildingInterior{RecipeIndex=(int)variant["recipeIndex"],LegacyPath=(string)variant["prefab"],Resource=ResourcePath(AssetDatabase.GetAssetPath(converter.Prefab((string)variant["prefab"]))),RoofNodes=variant["roofNodes"].Values<string>().ToArray()});
                var roofNodes=row["roofNodes"].Values<string>().ToArray();
                TownBuildingInterior boundInterior=null;
                if(row["boundInterior"] is JValue shell)
                {
                    string path=(string)shell;
                    boundInterior=new TownBuildingInterior{LegacyPath=path,Resource=ResourcePath(AssetDatabase.GetAssetPath(converter.Prefab(path))),RoofNodes=roofNodes};
                }
                converter.ModelOverrides=null;
                buildings.Add(new TownBuildingAsset{
                    Kind=(string)row["key"],Exterior=Model(row),Interior=ResourcePath(interior),RoofNodes=roofNodes,Interiors=variants.ToArray(),
                    BoundExterior=row["boundExterior"]!=null?Model(row["boundExterior"]):null,BoundInterior=boundInterior,
                });
            }
            var actors=new List<TownActorAsset>();
            foreach(var row in data["actors"])actors.Add(new TownActorAsset{Key=(string)row["key"],Role=(string)row["role"],SimulationRole=(string)row["simulationRole"],Model=(string)row["model"],Resource=Model(row)});
            var alternates=new List<TownActorAsset>();
            foreach(var row in data["alternateActors"])alternates.Add(new TownActorAsset{Key=(string)row["key"],Model=(string)row["model"],Resource=Model(row)});
            var props=new List<TownResource>();
            foreach(var row in data["props"])props.Add(new TownResource{LegacyPath=(string)row["key"],ModelResource=Model(row),Resource=row["prefab"]!=null?ResourcePath(AssetDatabase.GetAssetPath(converter.Prefab((string)row["prefab"]))):Model(row)});
            var animations=new List<TownResource>();
            foreach(var row in data["files"].Where(x=>((string)x["legacyPath"]).EndsWith(".ani",StringComparison.Ordinal)))
            {
                string legacy=(string)row["legacyPath"];
                var source=AssetDatabase.LoadAssetAtPath<UrhoAnimationAsset>(UrhoXmlAssets.TownRoot+"/"+legacy);
                if(!source)throw new FileNotFoundException("Adopted animation failed import: "+legacy);
                string path=ResourcesRoot+"/Animations/"+Digest(legacy)+".asset";
                Directory.CreateDirectory(Path.GetDirectoryName(path));
                var existing=AssetDatabase.LoadAssetAtPath<UrhoAnimationAsset>(path);
                if(existing&&existing.SourceSha256==source.SourceSha256){animations.Add(new TownResource{LegacyPath=legacy,Resource=ResourcePath(path)});continue;}
                if(existing)EditorUtility.CopySerialized(source,existing);
                else AssetDatabase.CreateAsset(UnityEngine.Object.Instantiate(source),path);
                animations.Add(new TownResource{LegacyPath=legacy,Resource=ResourcePath(path)});
            }
            string catalogPath=ResourcesRoot+"/catalog.asset";
            var catalog=AssetDatabase.LoadAssetAtPath<TownAssetCatalog>(catalogPath);
            if(!catalog){catalog=ScriptableObject.CreateInstance<TownAssetCatalog>();AssetDatabase.CreateAsset(catalog,catalogPath);}
            catalog.Buildings=buildings.ToArray();catalog.Actors=actors.ToArray();catalog.AlternateActors=alternates.ToArray();catalog.Props=props.ToArray();catalog.Animations=animations.ToArray();
            var construction=new List<TownConstructionAsset>();
            foreach(var entry in ((JObject)data["construction"]).Properties())
                construction.Add(new TownConstructionAsset{LegacyPath=entry.Name,Resource=ResourcePath(AssetDatabase.GetAssetPath(converter.Prefab(entry.Name))),RangeJson=entry.Value.ToString(Newtonsoft.Json.Formatting.None)});
            catalog.Construction=construction.ToArray();
            // Strings keep the catalog from eagerly loading every rig, texture and clip.
            catalog.SkeletonMetadata=new JObject{["skeletons"]=data["skeletons"].DeepClone(),["nodeTransforms"]=data["nodeTransforms"].DeepClone()}.ToString(Newtonsoft.Json.Formatting.None);
            catalog.SourceManifestSha256=AssetDigest.Sha(File.ReadAllBytes(file));
            var terrain=new List<TownResource>();
            foreach(string legacy in new[]{"scheme1-v3/shared/Materials/TimberAndStone.xml","scheme1/environment/ContactShadow.xml","scheme1/environment/alluvium-v1/Soil.xml","scheme1/environment/cliff-v1/Bedrock.xml","river-meadow-v2/MeadowTurf.xml","river-meadow-v2/RiverWater.xml","river-meadow-v2/WetBankSurface.xml","scheme1/environment/kam-road/StoneSurface.xml"})
                terrain.Add(new TownResource{LegacyPath=legacy,Resource=ResourcePath(AssetDatabase.GetAssetPath(converter.Material(legacy)))});
            var originalAtlas=converter.Material("scheme1-v3/shared/Materials/TimberAndStone.xml");string constructionPath=ResourcesRoot+"/ConstructionAtlas.mat";var constructionAtlas=AssetDatabase.LoadAssetAtPath<Material>(constructionPath);
            if(!constructionAtlas){constructionAtlas=new Material(originalAtlas);AssetDatabase.CreateAsset(constructionAtlas,constructionPath);}else constructionAtlas.CopyPropertiesFromMaterial(originalAtlas);
            constructionAtlas.shader=Shader.Find("MerchantKnights/LegacyConstructionNormal");constructionAtlas.SetFloat("_UseNormal",1);EditorUtility.SetDirty(constructionAtlas);
            terrain.Single(x=>x.LegacyPath=="scheme1-v3/shared/Materials/TimberAndStone.xml").Resource=ResourcePath(constructionPath);
            string fogPath=ResourcesRoot+"/Fog.mat";var fog=AssetDatabase.LoadAssetAtPath<Material>(fogPath);
            if(!fog){fog=new Material(Shader.Find("MerchantKnights/LegacyUnlit"));AssetDatabase.CreateAsset(fog,fogPath);}
            terrain.Add(new TownResource{LegacyPath="",Resource=ResourcePath(fogPath)});
            foreach(var entry in new[]{new[]{"@NoTexture","MerchantKnights/LegacyLit"},new[]{"@NoTextureUnlit","MerchantKnights/LegacyUnlit"}})
            {
                string path=ResourcesRoot+"/"+entry[0].Substring(1)+".mat";var material=AssetDatabase.LoadAssetAtPath<Material>(path);
                if(!material){material=new Material(Shader.Find(entry[1]));AssetDatabase.CreateAsset(material,path);}
                terrain.Add(new TownResource{LegacyPath=entry[0],Resource=ResourcePath(path)});
            }
            catalog.Materials=terrain.ToArray();
            catalog.ReadinessMaterials=converter.MaterialCache.Select(x=>new TownResource{LegacyPath=x.Key,Resource=ResourcePath(AssetDatabase.GetAssetPath(x.Value))}).ToArray();
            EditorUtility.SetDirty(catalog);AssetDatabase.SaveAssets();AssetDatabase.Refresh();
            preparedManifest=manifest;
            Debug.Log("TOWN_CATALOG_PASS buildings="+buildings.Count+" actors="+actors.Count+" animations="+animations.Count+" props="+props.Count);
        }
    }
}
