// SPDX-License-Identifier: AGPL-3.0-only
// Direct equation port of the adopted river-meadow-v2/RiverWater.shader.
Shader "MerchantKnights/RiverWater"
{
 Properties{_RiverTime("River time",Float)=0 _WaterLight("Water light",Vector)=(1,1,1,0) _CloudCover("Cloud cover",Float)=0}
 SubShader{
  Tags{"RenderType"="Opaque"}
  Cull Back
  Pass{
   CGPROGRAM
   #pragma vertex vert
   #pragma fragment frag
   #pragma target 3.0
   #include "UnityCG.cginc"
   float _RiverTime,_CloudCover;float4 _WaterLight;
   struct Input{float4 vertex:POSITION;float2 uv:TEXCOORD0;float4 color:COLOR;};
   struct Output{float4 position:SV_POSITION;float2 uv:TEXCOORD0;float4 color:COLOR;};
   Output vert(Input i){Output o;o.position=UnityObjectToClipPos(i.vertex);o.uv=i.uv;o.color=i.color;return o;}
   float4 frag(Output input):SV_Target{
    float2 p=input.uv;float depth=saturate(input.color.a);
    float broad=sin(p.x*.34+p.y*.16+_RiverTime*.16);
    float crossflow=sin(p.x*.46-p.y*.64+_RiverTime*.17);
    float ripples=sin(p.x*1.20+p.y*7.80-_RiverTime*.90+1.65*crossflow+sin(p.x*1.9+p.y*.22));
    float ripple2=sin(p.x*.75-p.y*5.10+_RiverTime*.63+sin(p.x*.39+p.y*.21)*1.4);
    float surface=ripples*.67+ripple2*.23+crossflow*.10;
    float3 bed=lerp(float3(.080,.115,.061),float3(.009,.058,.047),smoothstep(0,.88,depth));
    float glint=smoothstep(.72,.98,surface)*smoothstep(-.15,.80,broad+crossflow*.6);
    float3 colour=lerp(bed,float3(.13,.185,.17),(.016+glint*.25)*(1-_CloudCover*.46));
    colour+=float3(.003,.006,.004)*broad+surface*.0025;
    float sand=(1-smoothstep(.015,.17,depth))*.17;
    colour=lerp(colour,float3(.12,.115,.061),sand);
    return float4(clamp(colour*_WaterLight.rgb,0,.68),1);
   }
   ENDCG
  }
 }
}
