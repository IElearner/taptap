// SPDX-License-Identifier: AGPL-3.0-only
// Input mapping checked against the installed UrhoX native Metal shader cache.
sampler2D _MainTex, _NormalMap, _PackedMap, _AOMap, _EmissiveMap;
float4 _MatDiffColor, _MatSpecColor, _MatEmissiveColor, _TintColor;
float _Roughness, _Metallic, _TextureRoughnessFactor, _TextureMetallicFactor;
float _UseVertexColor, _UsePacked, _UseNormal;
struct Input { float2 uv_MainTex; float2 uv2_AOMap; float4 color : COLOR; };
void surf(Input input, inout SurfaceOutputStandardSpecular output)
{
    float4 color = tex2D(_MainTex, input.uv_MainTex) * _MatDiffColor;
    color.rgb = lerp(color.rgb, _TintColor.rgb * dot(color.rgb, float3(.299,.587,.114)), _TintColor.a);
    color *= lerp(float4(1,1,1,1), input.color, _UseVertexColor);
    float3 packed = tex2D(_PackedMap, input.uv_MainTex).rgb;
    float roughness = lerp(_Roughness, packed.r * _TextureRoughnessFactor, _UsePacked);
    float metallic = saturate(lerp(_Metallic, packed.g * _TextureMetallicFactor, _UsePacked));
    float f0 = .08 * max(_MatSpecColor.r, max(_MatSpecColor.g, _MatSpecColor.b));
    output.Specular = lerp(f0.xxx, color.rgb, metallic);
    // Unity's specular workflow removes reflectivity from diffuse. Undo that one
    // removal because the original shader removes only the metallic fraction.
    float reflectivity = max(output.Specular.r, max(output.Specular.g, output.Specular.b));
    output.Albedo = color.rgb * (1 - metallic) / max(.0001, 1 - reflectivity);
    output.Smoothness = 1 - saturate(roughness);
    output.Occlusion = lerp(1, packed.b, _UsePacked) * tex2D(_AOMap, input.uv2_AOMap).r;
    output.Emission = _MatEmissiveColor.rgb * tex2D(_EmissiveMap, input.uv_MainTex).rgb;
    output.Normal = normalize(lerp(float3(0,0,1), tex2D(_NormalMap, input.uv_MainTex).rgb * 2 - 1, _UseNormal));
    output.Alpha = color.a;
}
