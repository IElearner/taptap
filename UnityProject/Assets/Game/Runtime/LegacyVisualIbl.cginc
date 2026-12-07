// Source-specific indirect lighting. Include after UnityPBSLighting.cginc.
// Source: engine-res1.36 GI.sh/DisneyBRDF.glsl; active V5 AMBIENT_COLOR branch.
#ifndef LEGACY_VISUAL_IBL_HOOK
#define LEGACY_VISUAL_IBL_HOOK
#include "UnityPBSLighting.cginc"
#include "LegacyNativePbrDirect.cginc"
samplerCUBE _LegacySourceEnvCube;
float4 _LegacySourceAmbient,_LegacySourceEnvSinCos;
float _LegacySourceIblEnabled,_LegacySourceSpecIntensity,_LegacySourceRgbm,_LegacySourceAmbientOcclusionIntensity;
float3 LegacySourceEnvBRDF(float3 specularColor,float roughness,float noV)
{
 float4 r=roughness*float4(-1,-.0275,-.572,.022)+float4(1,.0425,1.04,-.04);
 float a004=min(r.x*r.x,exp2(-9.28*noV))*r.x+r.y;
 float2 ab=float2(-1.04,1.04)*a004+r.zw;
 ab.y*=saturate(50*specularColor.g);return specularColor*ab.x+ab.y;
}
float3 LegacySourceIndirect(SurfaceOutputStandardSpecular s,float3 viewDir)
{
 float3 n=normalize(s.Normal),v=normalize(viewDir);float nv=saturate(dot(n,v));
 float roughness=1-s.Smoothness;
 float3 cubeR=2*nv*n-v;
 cubeR.zx=float2(dot(cubeR.zx,float2(_LegacySourceEnvSinCos.w,-_LegacySourceEnvSinCos.z)),dot(cubeR.zx,_LegacySourceEnvSinCos.zw));
 float mip=roughness*(1.7-.7*roughness)*6;
 float4 envSample=texCUBElod(_LegacySourceEnvCube,float4(cubeR,mip));
 float3 radiance=envSample.rgb*lerp(1,envSample.a*6,_LegacySourceRgbm)*_LegacySourceSpecIntensity+_LegacySourceAmbient.rgb;
 float reflectivity=max(s.Specular.r,max(s.Specular.g,s.Specular.b));
 // Reverses the explicit diffuse-workflow compensation in LegacyPbrSurface.
 float3 diffuse=s.Albedo*(1-reflectivity);
 // AMBIENT_COLOR zeros native SH; inherited diff=.3 does not contribute here.
 return (_LegacySourceAmbient.rgb*diffuse+ radiance*LegacySourceEnvBRDF(s.Specular,roughness,nv))*s.Occlusion*_LegacySourceAmbientOcclusionIntensity;
}
inline half4 LightingLegacySource(SurfaceOutputStandardSpecular s,float3 viewDir,UnityGI gi)
{
 if(_LegacySourceIblEnabled<.5)return LightingStandardSpecular(s,viewDir,gi);
 s.Normal=normalize(s.Normal);
 half oneMinusReflectivity=1-SpecularStrength(s.Specular);
 half3 diffuse=s.Albedo*oneMinusReflectivity;
 half outputAlpha;
 diffuse=PreMultiplyAlpha(diffuse,s.Alpha,oneMinusReflectivity,outputAlpha);
 half4 c=half4(LegacyNativeDirectBRDF(diffuse,s.Specular,1-s.Smoothness,s.Normal,viewDir,gi.light.dir)*gi.light.color,outputAlpha);
 #if defined(UNITY_PASS_FORWARDBASE)
  c.rgb+=LegacySourceIndirect(s,viewDir);
 #endif
 return c;
}
inline void LightingLegacySource_GI(SurfaceOutputStandardSpecular s,UnityGIInput data,inout UnityGI gi)
{
 LightingStandardSpecular_GI(s,data,gi);
}
#endif
