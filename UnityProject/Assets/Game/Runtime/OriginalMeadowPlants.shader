// Original MeadowPlants.shader: opaque curved leaves, unlit, cull_disabled.
Shader "MerchantKnights/OriginalMeadowPlants"
{
 Properties{_MainTex("Original bank_atlas",2D)="white"{} _meadow_light("Original meadow_light",Vector)=(1,1,1,0)}
 SubShader{Tags{"RenderType"="Opaque"} Cull Off ZWrite On
 Pass{CGPROGRAM
 #pragma vertex vert
 #pragma fragment frag
 #pragma multi_compile_fog
 #include "UnityCG.cginc"
 sampler2D _MainTex;float3 _meadow_light;
 struct appdata{float4 vertex:POSITION;float2 uv:TEXCOORD0;float4 color:COLOR;};
 struct v2f{float4 pos:SV_POSITION;float2 uv:TEXCOORD0;float4 color:COLOR;UNITY_FOG_COORDS(1)};
 v2f vert(appdata v){v2f o;o.pos=UnityObjectToClipPos(v.vertex);o.uv=v.uv;o.color=v.color;UNITY_TRANSFER_FOG(o,o.pos);return o;}
 float4 frag(v2f i):SV_Target{float4 c=float4(i.color.rgb*tex2D(_MainTex,i.uv).rgb*_meadow_light*.92,1);UNITY_APPLY_FOG(i.fogCoord,c);return c;}
 ENDCG}
 }
 Fallback Off
}
