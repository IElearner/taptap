// SPDX-License-Identifier: AGPL-3.0-only
#if UNITY_EDITOR
using System.IO;
using UnityEditor;
using UnityEngine;
namespace MerchantKnights.Editor
{
    public static class PrepareLegacyVisualPostProcess
    {
        public static void Run()
        {
            const string shaderPath="Assets/Game/Shaders/LegacyVisualPostProcess.shader";
            const string materialPath="Assets/Game/Resources/LegacyVisualPostProcess.mat";
            var shader=AssetDatabase.LoadAssetAtPath<Shader>(shaderPath);
            if(shader==null||!shader.isSupported)throw new System.InvalidOperationException("Missing/unsupported original postprocess shader: "+shaderPath);
            Directory.CreateDirectory(Path.GetDirectoryName(materialPath));
            var material=AssetDatabase.LoadAssetAtPath<Material>(materialPath);
            if(material==null){material=new Material(shader);AssetDatabase.CreateAsset(material,materialPath);}else material.shader=shader;
            material.SetFloat("_Threshold",2.5f);material.SetFloat("_Weight",.035f);material.SetFloat("_TonemapEnabled",1);
            EditorUtility.SetDirty(material);AssetDatabase.SaveAssets();
        }
    }
}
#endif
