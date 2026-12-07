// SPDX-License-Identifier: AGPL-3.0-only
// Original ConstructionView switches its unchanged metric atlas to DiffNormal.
Shader "MerchantKnights/LegacyConstructionNormal"
{
 Properties {
  _MainTex("Original construction atlas",2D)="white"{}
  _NormalMap("Original RGB normal atlas",2D)="bump"{}
  _MatDiffColor("Original colour",Vector)=(1,1,1,1)
  _MatSpecColor("Original specular",Vector)=(.02,.02,.02,8)
  _SpecColor("Specular colour",Color)=(.02,.02,.02,1)
  _MatEmissiveColor("Original emission",Vector)=(0,0,0,0)
  _UseVertexColor("Vertex colour",Float)=0
  _UseNormal("RGB normal enabled",Float)=1
  [Enum(UnityEngine.Rendering.CullMode)] _Cull("Cull",Float)=2
 }
 SubShader {
  Tags{"RenderType"="Opaque"}
  Cull [_Cull]
  CGPROGRAM
  #pragma target 3.0
  #pragma surface surf BlinnPhong fullforwardshadows addshadow
  #define surf LegacyConstructionBaseSurf
  #include "LegacyLitSurface.cginc"
  #undef surf
  sampler2D _NormalMap;
  float _UseNormal;
  void surf(Input input,inout SurfaceOutput output)
  {
   LegacyConstructionBaseSurf(input,output);
   output.Normal=normalize(lerp(float3(0,0,1),tex2D(_NormalMap,input.uv_MainTex).rgb*2-1,_UseNormal));
  }
  ENDCG
 }
 Fallback Off
}
