// Source graph: official local engine-res 1.36, BloomHDR/post_process/samplers.
// Adaptation retains the scalar operations and sample coordinates; no LUT or
// Unity colour grading. FXAA v2: Timothy Lottes/NVIDIA, original Urho3D adaptation.
Shader "Hidden/MerchantKnights/LegacyVisualPostProcess"
{
 Properties { _MainTex("Source",2D)="black"{} _OtherTex("Bloom",2D)="black"{} }
 SubShader
 {
  Cull Off ZWrite Off ZTest Always
  CGINCLUDE
  #include "UnityCG.cginc"
  sampler2D _MainTex,_OtherTex;float4 _MainTex_TexelSize;float2 _Offset;float _Threshold,_Weight,_TonemapEnabled;
  float4 Blur(float2 uv)
  {
   return .25*(tex2D(_MainTex,uv+_Offset)+tex2D(_MainTex,uv+float2(-_Offset.x,_Offset.y))+tex2D(_MainTex,uv-_Offset)+tex2D(_MainTex,uv+float2(_Offset.x,-_Offset.y)));
  }
  float3 SourceAces(float3 x) { return saturate((x*(2.51*x+.03))/(x*(2.43*x+.59)+.14)); }
  float4 Extract(v2f_img i):SV_Target
  {
   float4 c=tex2D(_MainTex,i.uv);float lum=dot(c.rgb,float3(.2126,.7152,.0722));
   c.rgb=clamp(c.rgb*(max(0,lum-_Threshold)/(lum+1e-4)),0,100);return c;
  }
  float4 Down(v2f_img i):SV_Target { return Blur(i.uv); }
  float4 Up(v2f_img i):SV_Target { return float4(Blur(i.uv).rgb+tex2D(_OtherTex,i.uv).rgb,1); }
  float4 Combine(v2f_img i):SV_Target
  {
   float3 c=tex2D(_MainTex,i.uv).rgb+tex2D(_OtherTex,i.uv).rgb*_Weight;
   return float4(_TonemapEnabled!=0?SourceAces(c):c,1);
  }
  float4 Fxaa(v2f_img i):SV_Target
  {
   float2 inv=abs(_MainTex_TexelSize.xy),p=inv*.4;
   float3 nw=tex2D(_MainTex,i.uv+float2(-p.x,-p.y)).rgb,ne=tex2D(_MainTex,i.uv+float2(p.x,-p.y)).rgb;
   float3 sw=tex2D(_MainTex,i.uv+float2(-p.x,p.y)).rgb,se=tex2D(_MainTex,i.uv+p).rgb,m=tex2D(_MainTex,i.uv).rgb;
   float3 luma=float3(.299,.587,.114);float a=dot(nw,luma),b=dot(ne,luma),c=dot(sw,luma),d=dot(se,luma),e=dot(m,luma);
   float lo=min(e,min(min(a,b),min(c,d))),hi=max(e,max(max(a,b),max(c,d)));
   // Preserve the original black-pixel division behaviour (no invented epsilon).
   if(!(((hi-lo)/lo)>=.5))return float4(m,1);
   float2 dir=float2(-((a+b)-(c+d)),(a+c)-(b+d));
   float reduce=max((a+b+c+d)*.03125,1.0/128.0);
   dir=clamp(dir/(min(abs(dir.x),abs(dir.y))+reduce),-8,8)*inv*.75;
   float3 rgbA=.5*(tex2D(_MainTex,i.uv+dir*(1.0/3.0-.5)).rgb+tex2D(_MainTex,i.uv+dir*(2.0/3.0-.5)).rgb);
   float3 rgbB=.5*rgbA+.25*(tex2D(_MainTex,i.uv-dir*.5).rgb+tex2D(_MainTex,i.uv+dir*.5).rgb);
   float lb=dot(rgbB,luma);return float4(lb<lo||lb>hi?rgbA:rgbB,1);
  }
  ENDCG
  Pass { CGPROGRAM
   #pragma vertex vert_img
   #pragma fragment Extract
   #pragma target 3.0
   ENDCG }
  Pass { CGPROGRAM
   #pragma vertex vert_img
   #pragma fragment Down
   #pragma target 3.0
   ENDCG }
  Pass { CGPROGRAM
   #pragma vertex vert_img
   #pragma fragment Up
   #pragma target 3.0
   ENDCG }
  Pass { CGPROGRAM
   #pragma vertex vert_img
   #pragma fragment Combine
   #pragma target 3.0
   ENDCG }
  Pass { CGPROGRAM
   #pragma vertex vert_img
   #pragma fragment Fxaa
   #pragma target 3.0
   ENDCG }
 }
 Fallback Off
}
