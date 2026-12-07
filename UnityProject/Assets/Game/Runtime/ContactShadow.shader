// SPDX-License-Identifier: AGPL-3.0-only
// Direct port of adopted Shaders/BLGL/Scheme1ContactShadow.shader.
Shader "MerchantKnights/ContactShadow"
{
 SubShader
 {
  Tags{"RenderType"="Transparent" "Queue"="Transparent"}
  Blend SrcAlpha OneMinusSrcAlpha
  Cull Off
  ZWrite Off
  Pass
  {
   CGPROGRAM
   #pragma vertex vert
   #pragma fragment frag
   #include "UnityCG.cginc"
   struct appdata{float4 vertex:POSITION;float2 uv:TEXCOORD0;};
   struct v2f{float4 vertex:SV_POSITION;float2 uv:TEXCOORD0;};
   v2f vert(appdata input){v2f output;output.vertex=UnityObjectToClipPos(input.vertex);output.uv=input.uv;return output;}
   float4 frag(v2f input):SV_Target
   {
    float2 q=abs(input.uv*2.0-1.0);
    float edge=length(max(q-float2(.70,.70),float2(0,0)));
    return float4(.07,.09,.045,(1.0-smoothstep(.02,.33,edge))*.22);
   }
   ENDCG
  }
 }
}
