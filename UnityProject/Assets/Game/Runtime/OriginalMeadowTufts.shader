// Original MeadowTufts.shader: unlit, blend_mix, depth_draw_never, cull_disabled.
Shader "MerchantKnights/OriginalMeadowTufts"
{
 Properties{_MainTex("Original blades atlas",2D)="white"{} _grass_light("Original grass_light",Vector)=(1,1,1,0) _distance_fade("Original distance_fade",Float)=1}
 SubShader{Tags{"Queue"="Transparent" "RenderType"="Transparent"} Cull Off ZWrite Off Blend SrcAlpha OneMinusSrcAlpha
 Pass{CGPROGRAM
 #pragma vertex vert
 #pragma fragment frag
 #pragma multi_compile_fog
 #include "UnityCG.cginc"
 sampler2D _MainTex;float3 _grass_light;float _distance_fade;
 struct appdata{float4 vertex:POSITION;float2 uv:TEXCOORD0;float4 color:COLOR;};
 struct v2f{float4 pos:SV_POSITION;float2 uv:TEXCOORD0;float4 color:COLOR;UNITY_FOG_COORDS(1)};
 v2f vert(appdata v){v2f o;o.pos=UnityObjectToClipPos(v.vertex);o.uv=v.uv;o.color=v.color;UNITY_TRANSFER_FOG(o,o.pos);return o;}
 float4 frag(v2f i):SV_Target{float4 leaf=tex2D(_MainTex,i.uv);float4 c=float4(leaf.rgb*i.color.rgb*_grass_light,leaf.a*i.color.a*_distance_fade);UNITY_APPLY_FOG(i.fogCoord,c);return c;}
 ENDCG}
 }
 Fallback Off
}
