// SPDX-License-Identifier: AGPL-3.0-only
Shader "MerchantKnights/LegacyPbrAlpha"
{
    Properties
    {
        _MainTex("Original diffuse", 2D) = "white" {}
        _NormalMap("Original RGB normal", 2D) = "bump" {}
        _PackedMap("Original roughness / metallic / AO", 2D) = "white" {}
        _AOMap("Original AO", 2D) = "white" {}
        _EmissiveMap("Original emissive", 2D) = "white" {}
        _MatDiffColor("Original diffuse factor", Vector) = (1,1,1,1)
        _MatSpecColor("Original specular factor", Vector) = (.5,.5,.5,1)
        _MatEmissiveColor("Original emissive factor", Vector) = (0,0,0,0)
        _TintColor("Original tint", Vector) = (0,0,0,0)
        _Roughness("Original roughness", Float) = .5
        _Metallic("Original metallic", Float) = 0
        _TextureRoughnessFactor("Texture roughness factor", Float) = 1
        _TextureMetallicFactor("Texture metallic factor", Float) = 1
        _UsePacked("Packed texture enabled", Float) = 0
        _UseNormal("RGB normal enabled", Float) = 0
        _UseVertexColor("Vertex color enabled", Float) = 0
        [Enum(UnityEngine.Rendering.CullMode)] _Cull("Cull", Float) = 2
    }
    SubShader
    {
        Tags { "RenderType"="Transparent" "Queue"="Transparent" }
        LOD 300
        Cull [_Cull]
        CGPROGRAM
        #pragma target 3.0
        #pragma surface surf LegacySource fullforwardshadows exclude_path:deferred alpha:fade
        #include "UnityPBSLighting.cginc"
        #include "LegacyPbrSurface.cginc"
        #include "LegacyVisualIbl.cginc"
        ENDCG
    }
    Fallback Off
}
