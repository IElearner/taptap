Shader "Hidden/MerchantKnights/ColorContractProbe"
{
 Properties{_ProbeMode("Probe mode",Float)=0}
 SubShader{Tags{"RenderType"="Opaque" "Queue"="Geometry"} Pass{Tags{"LightMode"="ForwardBase"} Lighting On Cull Off ZWrite On ZTest LEqual
 CGPROGRAM
 #pragma vertex vert
 #pragma fragment frag
 #pragma multi_compile_fwdbase
 #pragma multi_compile_fog
 #include "UnityCG.cginc"
 #include "Lighting.cginc"
 float _ProbeMode;
 struct Input{float4 vertex:POSITION;float3 normal:NORMAL;};
 float4 vert(Input v):SV_POSITION{return UnityObjectToClipPos(v.vertex);}
 float4 frag():SV_Target
 {
  // Read Unity's own ForwardBase uniforms, without applying fog, tone mapping,
  // light response, or framebuffer gamma. Alpha proves this fragment ran even
  // when a legitimately absent uniform is zero.
  if(_ProbeMode<.5)return float4(.125,.375,.625,1);
  if(_ProbeMode<1.5)return float4(_LightColor0.rgb,1);
  if(_ProbeMode<2.5)return float4(unity_AmbientSky.rgb,1);
  if(_ProbeMode<3.5)return float4(UNITY_LIGHTMODEL_AMBIENT.rgb,1);
  if(_ProbeMode<4.5)return float4(unity_FogColor.rgb,1);
  return float4(ShadeSH9(float4(0,1,0,1)),1);
 }
 ENDCG}}
}
