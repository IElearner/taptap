// SPDX-License-Identifier: AGPL-3.0-only
Shader "MerchantKnights/LegacyUnlit"
{
 Properties{_MatDiffColor("Colour",Vector)=(1,1,1,1)}
 SubShader{Tags{"RenderType"="Opaque"} Pass{
  CGPROGRAM
  #pragma vertex vert
  #pragma fragment frag
  #include "UnityCG.cginc"
  float4 _MatDiffColor;
  float4 vert(float4 vertex:POSITION):SV_POSITION{return UnityObjectToClipPos(vertex);}
  float4 frag():SV_Target{return _MatDiffColor;}
  ENDCG
 }}
}
