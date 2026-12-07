// SPDX-License-Identifier: AGPL-3.0-only
Shader "MerchantKnights/LegacyLit"
{
 Properties {
  _MainTex("Original diffuse",2D)="white"{}
  _MatDiffColor("Original colour",Vector)=(1,1,1,1)
  _MatSpecColor("Original specular",Vector)=(.02,.02,.02,8)
  _SpecColor("Specular colour",Color)=(.02,.02,.02,1)
  _MatEmissiveColor("Original emission",Vector)=(0,0,0,0)
  _UseVertexColor("Vertex colour",Float)=0
  [Enum(UnityEngine.Rendering.CullMode)] _Cull("Cull",Float)=2
 }
 SubShader {
  Tags{"RenderType"="Opaque"}
  Cull [_Cull]
  CGPROGRAM
  #pragma target 3.0
  #pragma surface surf BlinnPhong fullforwardshadows addshadow
  #include "LegacyLitSurface.cginc"
  ENDCG
 }
 Fallback Off
}
