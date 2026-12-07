// SPDX-License-Identifier: AGPL-3.0-only
// Exact active native macOS PBRLitSolid direct-light path:
// RENDER_QUALITY=2, USE_DIFFUSE_LAMBERT_BRDF=1, UNITY_BRDF_GGX=1.
// Source constants/functions: constants.sh, PBR/PBRCommon.glsl,
// PBR/MaterialDiffuseResponse.sh, PBR/DisneyBRDF.glsl.
// No light scaling, fitted colors, material changes or environment changes.
#ifndef LEGACY_NATIVE_PBR_DIRECT
#define LEGACY_NATIVE_PBR_DIRECT
float3 LegacyNativeDirectBRDF(float3 diffuseColor,float3 specularColor,float perceptualRoughness,float3 normalDirection,float3 viewDirection,float3 lightDirection)
{
 float3 lightVec=normalize(lightDirection);
 float3 halfDirection=normalize(viewDirection+lightDirection);
 float NdotV=abs(dot(normalDirection,viewDirection));
 float NdotL=clamp(dot(normalDirection,lightVec),0.0001,1.0);
 float NdotH=clamp(dot(normalDirection,halfDirection),0.0001,1.0);
 float LdotH=clamp(dot(lightVec,halfDirection),0.0001,1.0);
 float roughness=max(perceptualRoughness*perceptualRoughness,0.002);
 float lambdaV=NdotL*(NdotV*(1.0-roughness)+roughness);
 float lambdaL=NdotV*(NdotL*(1.0-roughness)+roughness);
 float V=0.5/(lambdaV+lambdaL+0.0001);
 float a2=roughness*roughness;
 float d=(NdotH*a2-NdotH)*NdotH+1.0;
 d=max(d,0.0001);
 float D=0.31830988618*a2/(d*d+0.00002);
 float x=1.0-LdotH;
 float t=x*x*x*x*x;
 float3 F=specularColor+(1.0-specularColor)*t;
 // Native Lambert has 1/pi. Native GGX has no Unity legacy pi multiplier.
 return(diffuseColor*0.31830988618+V*D*F)*NdotL;
}
#endif
