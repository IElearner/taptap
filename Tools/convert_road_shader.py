#!/usr/bin/env python3
"""Mechanically port the adopted project-owned surface equations to Unity HLSL."""
import hashlib
import json
import re
from pathlib import Path

game=Path(__file__).resolve().parents[1]
source=game.parent/'LegacyPrivate/LegacyPublish/assets/Shaders/BLGL/StoneBrickRoad.shader'
raw=source.read_text()
helpers=raw[raw.index('vec3 path_hash'):raw.index('void fragment()')]
fragment=raw[raw.index('void fragment()')+len('void fragment()'):].strip()
assert fragment.startswith('{') and fragment.endswith('}')
fragment=fragment[1:-1]
def convert(text):
    text=re.sub(r'vec([234])\((-?[\d.]+)\)',lambda m:'float'+m[1]+'('+','.join([m[2]]*int(m[1]))+')',text)
    for before,after in [('vec2','float2'),('vec3','float3'),('vec4','float4'),('fract(','frac('),('mix(','lerp(')]:text=text.replace(before,after)
    return text
fragment=convert(fragment).replace('UV','input.uv').replace('VERTEX.xz','input.world.xz')
fragment=fragment.replace('texture(weathered_setts, world / 3.62)','tex2D(_WeatheredSetts, float2(world.x/3.62,1-world.y/3.62))').replace('road_light','_RoadLight.rgb')
prefix='''// SPDX-License-Identifier: AGPL-3.0-only
// Generated from the adopted StoneBrickRoad.shader; change the source or converter, not equations here.
Shader "MerchantKnights/StoneRoad" {
 Properties{_WeatheredSetts("Adopted weathered setts",2D)="white"{} _RoadLight("Road light",Vector)=(1,1,1,0)}
 SubShader{Tags{"RenderType"="Transparent" "Queue"="Transparent"} Blend SrcAlpha OneMinusSrcAlpha ZWrite Off Cull Back
 Pass{CGPROGRAM
 #pragma target 3.0
 #pragma vertex vert
 #pragma fragment frag
 #include "UnityCG.cginc"
 sampler2D _WeatheredSetts;float4 _RoadLight;
 struct Input{float4 vertex:POSITION;float2 uv:TEXCOORD0;};
 struct Output{float4 position:SV_POSITION;float2 uv:TEXCOORD0;float3 world:TEXCOORD1;};
 Output vert(Input i){Output o;o.position=UnityObjectToClipPos(i.vertex);o.uv=i.uv;o.world=mul(unity_ObjectToWorld,i.vertex).xyz;return o;}
'''
code=prefix+convert(helpers)+'\nfloat4 frag(Output input):SV_Target { float3 ALBEDO;float ALPHA;\n'+fragment+'\nreturn float4(ALBEDO,ALPHA);}\nENDCG\n}}}\n'
(game/'UnityProject/Assets/Game/Runtime/StoneRoad.shader').write_text(code)
(game/'Docs/validation/road-shader-conversion.json').write_text(json.dumps(dict(legacyPath='Shaders/BLGL/StoneBrickRoad.shader',sourceSHA256=hashlib.sha256(source.read_bytes()).hexdigest(),converter='Tools/convert_road_shader.py',changes=['Surface language wrapper to ShaderLab/HLSL','Vertex position passed as world varying','Texture V sampling adapted to Unity PNG convention'],equationsRedesigned=False,visualAcceptance='pending'),indent=2)+'\n')
print('Converted original stone-road equations to HLSL.')
