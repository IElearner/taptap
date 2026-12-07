// SPDX-License-Identifier: AGPL-3.0-only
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
float3 path_hash(float2 p) {
    float3 h = frac(float3(p.x, p.y, p.x + p.y) * float3(0.1031, 0.11369, 0.13787));
    h += dot(h, h.yzx + float3(19.19,19.19,19.19));
    return frac((h.xxy + h.yzz) * h.zyx);
}

float earth_noise(float2 position) {
    float2 cell = floor(position);
    float2 f = frac(position);
    float2 u = f * f * (float2(3.0,3.0) - 2.0 * f);
    float a = path_hash(cell).x;
    float b = path_hash(cell + float2(1.0, 0.0)).x;
    float c = path_hash(cell + float2(0.0, 1.0)).x;
    float d = path_hash(cell + float2(1.0, 1.0)).x;
    return lerp(lerp(a, b, u.x), lerp(c, d, u.x), u.y);
}

// Positive inside the union of two half-planes and a rounded outer corner.
float corner_cut(float2 d) {
    return max(max(d.x, d.y), 0.1 - length(d));
}

float road_contour(float2 p, float mask) {
    float family = 0.0;
    float turn = 0.0;
    if (mask == 2.0 || mask == 8.0 || mask == 10.0) { turn = 1.0; }
    if (mask == 3.0) { family = 1.0; turn = 3.0; }
    if (mask == 6.0) { family = 1.0; }
    if (mask == 9.0) { family = 1.0; turn = 2.0; }
    if (mask == 12.0) { family = 1.0; turn = 1.0; }
    if (mask == 7.0) { family = 2.0; }
    if (mask == 11.0) { family = 2.0; turn = 3.0; }
    if (mask == 13.0) { family = 2.0; turn = 2.0; }
    if (mask == 14.0) { family = 2.0; turn = 1.0; }
    if (turn == 1.0) { p = float2(p.y, 1.0 - p.x); }
    if (turn == 2.0) { p = float2(1.0 - p.x, 1.0 - p.y); }
    if (turn == 3.0) { p = float2(1.0 - p.y, p.x); }

    float bottom_right = corner_cut(float2(0.9 - p.x, 0.9 - p.y));
    float top_right = corner_cut(float2(0.9 - p.x, p.y - 0.1));
    if (mask == 15.0) {
        float top_left = corner_cut(float2(p.x - 0.1, p.y - 0.1));
        float bottom_left = corner_cut(float2(p.x - 0.1, 0.9 - p.y));
        return min(min(top_right, bottom_right), min(top_left, bottom_left));
    }
    // Broad curved elbow, retaining KaM's filled diagonal shoulder.
    if (family == 1.0) {
        return min(0.9 - length(p - float2(1.0,1.0)), bottom_right);
    }
    // Gentle interior sway ends flat at every shared edge. All connected
    // ports have identical 0.1..0.9 coverage, independent of the next mask.
    float wave = 0.025 * sin(p.y * 6.2831853) * pow(sin(p.y * 3.14159265), 2.0);
    float left = p.x - (0.1 + wave);
    if (family == 2.0) { return min(left, min(top_right, bottom_right)); }
    return min(left, 0.9 + wave - p.x);
}


float4 frag(Output input):SV_Target { float3 ALBEDO;float ALPHA;

    float mask = floor(input.uv.y * 16.0);
    float2 local_position = frac(input.uv * 16.0) * 2.0 - float2(0.5,0.5);
    float contour = road_contour(local_position, mask);
    float2 world = input.world.xz;
    float4 sett = tex2D(_WeatheredSetts, float2(world.x/3.62,1-world.y/3.62));
    float drift = earth_noise(world * 1.45 + float2(3.7, 8.2));
    float grit = earth_noise(world * 10.2 + float2(1.9, 3.7));

    // Let the lawn show through the low joints first. Bury the last broken
    // stones in a thin earthen verge before their exposed faces disappear.
    contour += (drift - 0.5) * 0.065 + (grit - 0.5) * 0.012;
    float terminal = 1.0;
    if (mask == 0.0 || mask == 1.0) { terminal = min(terminal, 1.0 - local_position.y); }
    if (mask == 0.0 || mask == 4.0) { terminal = min(terminal, local_position.y); }
    if (mask == 0.0 || mask == 2.0) { terminal = min(terminal, local_position.x); }
    if (mask == 0.0 || mask == 8.0) { terminal = min(terminal, 1.0 - local_position.x); }
    contour = min(contour, terminal - 0.045 + (drift - 0.5) * 0.075 + (grit - 0.5) * 0.03);
    float3 color = sett.rgb;
    float alpha = 1.0;
    if (contour < 0.14) {
        float apron = smoothstep(0.33, 0.74, drift);
        float ingress = smoothstep(0.40, 0.73, earth_noise(world * 2.35)) * 0.045;
        float exposed = contour - ingress + (sett.a - 0.55) * 0.032;
        float rock = smoothstep(0.000, 0.033, exposed - apron * 0.019);
        float soilEdge = contour + 0.006 + apron * 0.022 - ingress;
        float aa = max(fwidth(soilEdge), 0.002) + 0.004;
        // The real lawn and rooted blade batch supply the green verge. A
        // second painted grass strip used to form a dark, doubled outline.
        // Fade the thin worn soil lip directly onto that existing lawn.
        alpha = smoothstep(-aa, aa, soilEdge);
        color = lerp(sett.rgb * float3(0.64, 0.64, 0.50), sett.rgb, rock);
    }
    ALBEDO = color * _RoadLight.rgb;
    ALPHA = alpha;

return float4(ALBEDO,ALPHA);}
ENDCG
}}}
