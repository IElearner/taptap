// SPDX-License-Identifier: AGPL-3.0-only
// Literal vertex/fragment adaptation of frozen environment-atmosphere-v1/ValleyRain.shader.
Shader "MerchantKnights/ValleyRain"
{
 Properties{_fall_phase("Source fall phase",Float)=0 _wetness("Source wetness",Float)=0 _rain_focus("Source focus",Vector)=(0,0,0,0) _camera_right("Source camera right",Vector)=(1,0,0,0)}
 SubShader{Tags{"Queue"="Transparent" "RenderType"="Transparent"} Cull Off ZWrite Off Blend SrcAlpha OneMinusSrcAlpha
 Pass{CGPROGRAM
 #pragma vertex vert
 #pragma fragment frag
 #pragma multi_compile_fog
 #include "UnityCG.cginc"
 float _fall_phase,_wetness;float4 _rain_focus,_camera_right;
 struct Input{float4 vertex:POSITION;float4 color:COLOR;float2 uv:TEXCOORD0;};
 struct Output{float4 vertex:SV_POSITION;float4 color:COLOR;UNITY_FOG_COORDS(0)};
 Output vert(Input i){Output o;float falling=frac(_fall_phase+i.color.r);float h=(1-falling)*5.3;
 i.vertex.y+=h+i.uv.y*(.12+.10*i.color.g-5.5);i.vertex.x+=falling*.43-i.uv.y*.014;i.vertex.xyz+=_camera_right.xyz*(i.uv.x*.014);
 float edge=1-smoothstep(5,12,length(i.vertex.xz-_rain_focus.xy));i.color.a=edge*smoothstep(0,.12,falling)*(1-smoothstep(.80,1,falling));
 o.vertex=UnityObjectToClipPos(i.vertex);o.color=i.color;UNITY_TRANSFER_FOG(o,o.vertex);return o;}
 float4 frag(Output i):SV_Target{float4 color=float4(.65,.75,.81,_wetness*i.color.a*(.13+.12*i.color.b));UNITY_APPLY_FOG(i.fogCoord,color);return color;}
 ENDCG}
 }
}
