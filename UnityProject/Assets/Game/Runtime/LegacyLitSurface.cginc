// SPDX-License-Identifier: AGPL-3.0-only
sampler2D _MainTex;
float4 _MatDiffColor, _MatSpecColor, _MatEmissiveColor;
float _UseVertexColor;
struct Input { float2 uv_MainTex; float4 color : COLOR; };
void surf(Input input,inout SurfaceOutput output)
{
    float4 color=tex2D(_MainTex,input.uv_MainTex)*_MatDiffColor;
    color*=lerp(float4(1,1,1,1),input.color,_UseVertexColor);
    output.Albedo=color.rgb;output.Alpha=color.a;output.Normal=float3(0,0,1);
    output.Specular=_MatSpecColor.a/128;output.Gloss=1;output.Emission=_MatEmissiveColor.rgb;
}
