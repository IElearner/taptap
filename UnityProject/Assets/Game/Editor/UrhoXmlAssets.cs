// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Xml;
using System.Xml.Linq;
using MerchantKnights.Runtime;
using UnityEditor;
using UnityEngine;
using UnityEngine.Rendering;

namespace MerchantKnights.Editor
{
    // Explicit conversion: XML is parsed as source data; it is never renamed to .prefab/.mat.
    public sealed class UrhoXmlAssets
    {
        public const string CalibrationRoot = "Assets/Game/Calibration/LegacyAssets";
        public const string CalibrationOutput = "Assets/Game/Calibration/Converted";
        public const string TownRoot = "Assets/Game/Imported/Legacy";
        private readonly string input, output;
        public IReadOnlyDictionary<string,string> ModelOverrides;
        private readonly Dictionary<string, Material> materials = new Dictionary<string, Material>();
        public IReadOnlyDictionary<string,Material> MaterialCache=>materials;
        public UrhoXmlAssets(string inputRoot, string outputRoot) { input = inputRoot.TrimEnd('/'); output = outputRoot.TrimEnd('/'); }
        public static XElement Read(string file)
        {
            using var reader = XmlReader.Create(file, new XmlReaderSettings { DtdProcessing = DtdProcessing.Prohibit, XmlResolver = null });
            return XElement.Load(reader);
        }
        public static float[] Floats(string text) => text.Split((char[])null, StringSplitOptions.RemoveEmptyEntries).Select(x => float.Parse(x, CultureInfo.InvariantCulture)).ToArray();
        private static string Attribute(XElement element, string name, string fallback = null) => (string)element.Elements("attribute").SingleOrDefault(x => (string)x.Attribute("name") == name)?.Attribute("value") ?? fallback;
        private string Source(string relative)
        {
            if (string.IsNullOrEmpty(relative) || relative.Contains('\\') || relative.Split('/').Any(x => x == "..") || Path.IsPathRooted(relative))
                throw new FormatException("Unsafe legacy resource path: " + relative);
            return input + "/" + relative;
        }
        private string Destination(string relative, string extension)
        {
            Source(relative);
            string path = output + "/" + Path.ChangeExtension(relative, extension).Replace('\\', '/');
            Directory.CreateDirectory(Path.GetDirectoryName(path)); return path;
        }
        // Exact frozen UrhoX Material::ResetToDefaults uses unsigned order 128.
        // Meadow turf explicitly uses 1. Defaulting to zero reverses their
        // alpha ordering and paints turf over stone roads and near-field rain.
        public static void ApplyTransparentOrder(Material material,XElement source)
        {
            if(material.GetTag("RenderType",false,"")!="Transparent")return;
            int order=int.Parse((string)source.Element("renderorder")?.Attribute("value")??"128",CultureInfo.InvariantCulture);
            if(order<0||order>255)throw new FormatException("Frozen UrhoX render order must fit unsigned byte.");
            material.renderQueue=3000+order;
        }
        public Material Material(string relative)
        {
            if (materials.TryGetValue(relative, out var existing)) return existing;
            var source = Read(Source(relative));
            if (source.Name != "material") throw new FormatException("Not a legacy material: " + relative);
            if(source.Element("surfaceshader")!=null)
            {
                string surface=(string)source.Element("surfaceshader").Attribute("name");
                bool road=surface=="Shaders/BLGL/StoneBrickRoad.shader";
                bool contact=surface=="Shaders/BLGL/Scheme1ContactShadow.shader";
                if(surface!="river-meadow-v2/RiverWater.shader"&&!road&&!contact)throw new NotSupportedException("Surface shader needs an explicit port: "+surface);
                string customPath=Destination(relative,".mat");
                var custom=AssetDatabase.LoadAssetAtPath<Material>(customPath);
                var customShader=Shader.Find(contact?"MerchantKnights/ContactShadow":road?"MerchantKnights/StoneRoad":"MerchantKnights/RiverWater");
                if(!customShader)throw new InvalidOperationException("River water shader missing.");
                if(!custom){custom=new Material(customShader);AssetDatabase.CreateAsset(custom,customPath);}else custom.shader=customShader;
                foreach(var texture in source.Elements("surfacetexture"))
                {
                    if((string)texture.Attribute("name")!="weathered_setts")throw new NotSupportedException("Unmapped road texture.");
                    custom.SetTexture("_WeatheredSetts",AssetDatabase.LoadAssetAtPath<Texture2D>(Source((string)texture.Attribute("texture"))));
                }
                foreach(var parameter in source.Elements("parameter"))
                {
                    var values=Floats((string)parameter.Attribute("value"));
                    switch((string)parameter.Attribute("name"))
                    {
                        case "river_time":custom.SetFloat("_RiverTime",values[0]);break;
                        case "cloud_cover":custom.SetFloat("_CloudCover",values[0]);break;
                        case "water_light":custom.SetVector("_WaterLight",new Vector4(values[0],values[1],values[2],0));break;
                        default:throw new NotSupportedException("River parameter changed.");
                    }
                }
                ApplyTransparentOrder(custom,source);EditorUtility.SetDirty(custom);materials.Add(relative,custom);return custom;
            }
            string technique = (string)source.Elements("technique").First().Attribute("name");
            string name = Path.GetFileNameWithoutExtension(technique);
            bool pbr = name.StartsWith("PBR", StringComparison.Ordinal);
            if (!pbr && name != "NoTexture" && name != "NoTextureAlpha" && name != "Diff" && name != "DiffAlpha" && name != "DiffVCol")
                throw new NotSupportedException("Technique needs an explicit shader mapping: " + technique);
            bool alpha = name.EndsWith("Alpha", StringComparison.Ordinal);
            if (name.Contains("Mask")) throw new NotSupportedException("Alpha-mask mapping is not calibrated yet: " + technique);
            string path = Destination(relative, ".mat");
            var shader = Shader.Find("MerchantKnights/Legacy" + (pbr ? "Pbr" : "Lit") + (alpha ? "Alpha" : ""));
            if (!shader) throw new InvalidOperationException("Legacy PBR shader missing.");
            var result = AssetDatabase.LoadAssetAtPath<Material>(path);
            if (!result) { result = new Material(shader); AssetDatabase.CreateAsset(result, path); }
            else { result.shader = shader; }
            result.name = Path.GetFileNameWithoutExtension(relative);
            result.SetVector("_MatDiffColor", Vector4.one);
            result.SetVector("_MatSpecColor", new Vector4(.5f,.5f,.5f,1));
            result.SetVector("_MatEmissiveColor", Vector4.zero); result.SetVector("_TintColor", Vector4.zero);
            result.SetFloat("_Roughness", .5f); result.SetFloat("_Metallic", 0);
            result.SetFloat("_TextureRoughnessFactor", 1); result.SetFloat("_TextureMetallicFactor", 1);
            result.SetFloat("_UseVertexColor", name.Contains("VCol") ? 1 : 0);
            var defines = source.Element("shader");
            if (((string)defines?.Attribute("vsdefines") ?? "").Contains("VERTEXCOLOR")) result.SetFloat("_UseVertexColor", 1);
            result.SetFloat("_UsePacked", name.Contains("MetallicRough") ? 1 : 0);
            result.SetFloat("_UseNormal", name.Contains("Normal") ? 1 : 0);
            var textureUnits = new Dictionary<string,string> { ["diffuse"]="_MainTex", ["normal"]="_NormalMap", ["specular"]="_PackedMap", ["ao"]="_AOMap", ["emissive"]="_EmissiveMap" };
            foreach (var unit in textureUnits.Values) result.SetTexture(unit, null);
            foreach (var texture in source.Elements("texture"))
            {
                string unit = (string)texture.Attribute("unit");
                if (!textureUnits.TryGetValue(unit, out string property)) throw new NotSupportedException("Texture unit: " + unit);
                string asset = Source((string)texture.Attribute("name"));
                var value = AssetDatabase.LoadAssetAtPath<Texture2D>(asset);
                if (!value) throw new FileNotFoundException("Material texture not imported: " + asset);
                result.SetTexture(property, value);
            }
            var parameters = new Dictionary<string,string> { ["MatDiffColor"]="_MatDiffColor", ["MatSpecColor"]="_MatSpecColor", ["MatEmissiveColor"]="_MatEmissiveColor", ["TintColor"]="_TintColor", ["Roughness"]="_Roughness", ["Metallic"]="_Metallic", ["TextureMetallicFactor"]="_TextureMetallicFactor", ["TextureRoughnessFactor"]="_TextureRoughnessFactor" };
            foreach (var parameter in source.Elements("parameter"))
            {
                string key = (string)parameter.Attribute("name");
                if (!parameters.TryGetValue(key, out string property)) throw new NotSupportedException("Material parameter needs mapping: " + key);
                var value = Floats((string)parameter.Attribute("value"));
                if (value.Length == 1) result.SetFloat(property, value[0]);
                else if (value.Length == 3 || value.Length == 4) result.SetVector(property, new Vector4(value[0], value[1], value[2], value.Length == 4 ? value[3] : 0));
                else throw new FormatException("Unsupported material parameter size: " + key);
            }
            string cull = (string)source.Element("cull")?.Attribute("value") ?? "ccw";
            if (!pbr) result.SetVector("_SpecColor", result.GetVector("_MatSpecColor"));
            result.SetFloat("_Cull", cull == "none" ? 0 : cull == "cw" ? 1 : cull == "ccw" ? 2 : throw new NotSupportedException("Cull mode: " + cull));
            ApplyTransparentOrder(result,source);
            EditorUtility.SetDirty(result); materials.Add(relative, result); return result;
        }
        public void AssignMaterials(GameObject model, string[] relativePaths, bool castShadows = true)
        {
            var imported = model.GetComponent<UrhoImportedModel>();
            if (!imported) throw new FormatException("Model provenance missing.");
            foreach (var renderer in imported.SourceLodRenderers)
            {
                // Every original draw has exactly one material slot. Geometry index survives import.
                string label = renderer.gameObject.name;
                int geometry = int.Parse(label.Substring(8, label.IndexOf("_LOD", StringComparison.Ordinal) - 8), CultureInfo.InvariantCulture);
                if (geometry >= relativePaths.Length) throw new FormatException("Missing material slot " + geometry);
                renderer.sharedMaterial = Material(relativePaths[geometry]);
                renderer.shadowCastingMode = castShadows ? ShadowCastingMode.On : ShadowCastingMode.Off;
            }
        }
        private GameObject Node(XElement element)
        {
            var result = new GameObject(Attribute(element, "Name", "Node"));
            try
            {
                var p = Floats(Attribute(element, "Position", "0 0 0")); var q = Floats(Attribute(element, "Rotation", "1 0 0 0")); var s = Floats(Attribute(element, "Scale", "1 1 1"));
                result.transform.localPosition = new Vector3(p[0],p[1],p[2]); result.transform.localRotation = new Quaternion(q[1],q[2],q[3],q[0]); result.transform.localScale = new Vector3(s[0],s[1],s[2]);
                result.SetActive(Attribute(element, "Is Enabled", "true") == "true");
                foreach (var component in element.Elements("component"))
                {
                    string type = (string)component.Attribute("type");
                    if (type != "StaticModel") throw new NotSupportedException("Prefab component needs mapping: " + type);
                    string originalModel = Attribute(component, "Model").Split(';').Last();
                    string modelPath=ModelOverrides!=null&&ModelOverrides.TryGetValue(originalModel,out var replacement)?replacement:originalModel;
                    var prefab = AssetDatabase.LoadAssetAtPath<GameObject>(Source(modelPath));
                    if (!prefab) throw new FileNotFoundException("Model not imported: " + modelPath);
                    var model = (GameObject)PrefabUtility.InstantiatePrefab(prefab);
                    model.transform.SetParent(result.transform, false);
                    AssignMaterials(model, Attribute(component, "Material").Split(';').Skip(1).ToArray(), Attribute(component, "Cast Shadows", "false") == "true");
                }
                foreach (var child in element.Elements("node"))
                {
                    var instance = Node(child); instance.transform.SetParent(result.transform, false);
                }
                return result;
            }
            catch { UnityEngine.Object.DestroyImmediate(result); throw; }
        }
        public GameObject Prefab(string relative)
        {
            var source = Read(Source(relative));
            if (source.Name != "node") throw new NotSupportedException("Only original node prefabs are mapped.");
            var root = Node(source);
            try
            {
                var origin = root.AddComponent<UrhoPrefabProvenance>(); origin.LegacyPath = relative; origin.SourceSha256 = AssetDigest.Sha(File.ReadAllBytes(Source(relative)));
                // Unity adopts the .prefab filename as its root name. Put each
                // source prefab in its own directory so the original root name survives.
                return PrefabUtility.SaveAsPrefabAsset(root, Destination(Path.ChangeExtension(relative, null) + "/" + root.name + ".prefab", ".prefab"));
            }
            finally { UnityEngine.Object.DestroyImmediate(root); }
        }
        public static void PrepareCalibration()
        {
            AssetDatabase.Refresh(ImportAssetOptions.ForceSynchronousImport);
            var converter = new UrhoXmlAssets(CalibrationRoot, CalibrationOutput);
            converter.Prefab("building-roofs-v1/finished/htMill/Prefab.xml");
            converter.Material("tripo-cast-v1/utBaker/material.xml");
            AssetDatabase.SaveAssets(); AssetDatabase.Refresh();
            Debug.Log("XML_CALIBRATION_CONVERSION_PASS");
        }
    }

    public sealed class UrhoTextureSettings : AssetPostprocessor
    {
        // These shared maps are overridden at scene entry by VisualQuality.prepareFiltering.
        private static readonly System.Collections.Generic.HashSet<string> SceneAnisotropicMaps = new System.Collections.Generic.HashSet<string>(StringComparer.Ordinal)
        {
            "scheme1/environment/cliff-v1/MeadowTurf-v2.png",
            "scheme1/environment/cliff-v1/Limestone.png",
            "scheme1/environment/alluvium-v1/MineralSoil.png",
            "scheme1/environment/MeadowVergeAtlas.png",
            "scheme1/environment/kam-road/WeatheredSetts.png",
            "building-exteriors-v3/diffuse.png",
            "building-exteriors-v3/normal.png",
        };
        public override uint GetVersion() => 2;

        private void OnPreprocessTexture()
        {
            if (!assetPath.StartsWith(UrhoXmlAssets.CalibrationRoot + "/", StringComparison.Ordinal)
                && !assetPath.StartsWith(UrhoXmlAssets.TownRoot + "/", StringComparison.Ordinal)) return;
            var importer = (TextureImporter)assetImporter;
            importer.textureType = TextureImporterType.Default; // preserve RGB normals, no DXT5nm/normal-Z reconstruction
            importer.sRGBTexture = false; importer.mipmapEnabled = true;
            importer.wrapMode = TextureWrapMode.Repeat; importer.filterMode = FilterMode.Bilinear;
            importer.textureCompression = TextureImporterCompression.Uncompressed;
            importer.maxTextureSize = 16384; importer.npotScale = TextureImporterNPOTScale.None;
            string config = Path.ChangeExtension(assetPath, ".xml");
            if (!File.Exists(config)) return;
            var source = UrhoXmlAssets.Read(config);
            if (source.Name != "texture") return;
            importer.sRGBTexture = (string)source.Element("srgb")?.Attribute("enable") == "true";
            importer.mipmapEnabled = (string)source.Element("mipmap")?.Attribute("enable") != "false";
            string filter = (string)source.Element("filter")?.Attribute("mode");
            importer.filterMode = filter == "nearest" ? FilterMode.Point : filter == "trilinear" || filter == "anisotropic" ? FilterMode.Trilinear : FilterMode.Bilinear;
            importer.anisoLevel = filter == "anisotropic" ? (int?)source.Element("filter")?.Attribute("anisotropy") ?? 4 : 1;
            if (assetPath.StartsWith(UrhoXmlAssets.TownRoot + "/", StringComparison.Ordinal) &&
                SceneAnisotropicMaps.Contains(assetPath.Substring(UrhoXmlAssets.TownRoot.Length + 1)))
            {
                importer.filterMode = FilterMode.Trilinear;
                importer.anisoLevel = 8;
            }
            foreach (var address in source.Elements("address"))
            {
                string mode = (string)address.Attribute("mode"), coord = (string)address.Attribute("coord");
                var wrap = mode == "clamp" ? TextureWrapMode.Clamp : mode == "mirror" ? TextureWrapMode.Mirror : mode == "wrap" ? TextureWrapMode.Repeat : throw new NotSupportedException("Texture address: " + mode);
                if (coord == "u") importer.wrapModeU = wrap;
                else if (coord == "v") importer.wrapModeV = wrap;
                else throw new NotSupportedException("Texture coordinate: " + coord);
            }
        }
    }
}
