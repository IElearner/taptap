// SPDX-License-Identifier: AGPL-3.0-only
using System;
using UnityEngine;
namespace MerchantKnights.Runtime
{
    public static class LegacyVisualEnvironment
    {
        // Explicit branch selection: the texture compression is not proof of the
        // original compile-time URHO3D_MOBILE define. Confirm it with native probe.
        // Call only after the original cubemap is genuinely loaded.
        public static void Apply(Cubemap cube,bool nativeMobileRgbm,Vector3 ambient,float specularIntensity=.45f,float cubeAngle=290f,float followAngle=63.9666f,float ambientOcclusionIntensity=1f)
        {
            if(cube==null)throw new ArgumentNullException(nameof(cube));
            if(cube.mipmapCount!=7||cube.width!=64)throw new ArgumentException("Expected original 64px/7mip environment cube",nameof(cube));
            float angle=(cubeAngle+followAngle)*Mathf.Deg2Rad;float sin=Mathf.Sin(angle),cos=Mathf.Cos(angle);
            Shader.SetGlobalTexture("_LegacySourceEnvCube",cube);
            Shader.SetGlobalVector("_LegacySourceAmbient",new Vector4(ambient.x,ambient.y,ambient.z,1));
            Shader.SetGlobalVector("_LegacySourceEnvSinCos",new Vector4(sin,cos,sin,cos));
            Shader.SetGlobalFloat("_LegacySourceSpecIntensity",specularIntensity);
            Shader.SetGlobalFloat("_LegacySourceAmbientOcclusionIntensity",ambientOcclusionIntensity);
            Shader.SetGlobalFloat("_LegacySourceRgbm",nativeMobileRgbm?1:0);
            Shader.SetGlobalFloat("_LegacySourceIblEnabled",1);
        }
        public static void Disable(){Shader.SetGlobalFloat("_LegacySourceIblEnabled",0);}
    }
}
