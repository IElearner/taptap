// SPDX-License-Identifier: AGPL-3.0-only
using System.IO;
using System.Linq;
using Newtonsoft.Json.Linq;
using UnityEditor;
using UnityEngine;

namespace MerchantKnights.Editor
{
    public static class PrepareOriginalUi
    {
        public static void Run()
        {
            AssetDatabase.Refresh(ImportAssetOptions.ForceSynchronousImport);
            var data=JObject.Parse(File.ReadAllText("Assets/Game/Imported/Resources/OriginalUI/catalog.json"));
            foreach(var row in data["files"])
            {
                string path=(string)row["assetPath"];if(!(AssetImporter.GetAtPath(path)is TextureImporter importer))continue;
                bool changed=importer.textureType!=TextureImporterType.Default||importer.textureCompression!=TextureImporterCompression.Uncompressed||!importer.alphaIsTransparency||importer.mipmapEnabled||importer.maxTextureSize!=4096;
                if(!changed)continue;
                importer.textureType=TextureImporterType.Default;importer.textureCompression=TextureImporterCompression.Uncompressed;importer.alphaIsTransparency=true;importer.mipmapEnabled=false;importer.maxTextureSize=4096;importer.sRGBTexture=true;importer.wrapMode=TextureWrapMode.Clamp;importer.filterMode=FilterMode.Bilinear;importer.SaveAndReimport();
            }
            Debug.Log("ORIGINAL_UI_PREPARED assets="+data["files"].Count());
        }
    }
}
