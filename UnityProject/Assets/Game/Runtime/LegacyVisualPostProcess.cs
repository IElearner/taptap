// SPDX-License-Identifier: AGPL-3.0-only
// Port of the observed engine-res 1.36 GamePostProcess/BloomHDR graph.
using System;
using UnityEngine;
namespace MerchantKnights.Runtime
{
    [RequireComponent(typeof(Camera))]
    public sealed class LegacyVisualPostProcess : MonoBehaviour
    {
        // Assign the prepared asset: do not depend on Shader.Find in a Player.
        public Material Material;
        public bool FxaaEnabled = true;
        public float BloomThreshold = 2.5f;
        public float BloomWeight = .035f;
        public bool TonemapEnabled = true;
        // Output is tone-mapped LINEAR. The existing presenter performs display
        // encoding once. No default Unity ACES, exposure or colour grading.
        static RenderTexture Get(int w,int h)
        {
            if(!SystemInfo.SupportsRenderTextureFormat(RenderTextureFormat.RGB111110Float))
                throw new NotSupportedException("Original rg11b10 bloom targets are unsupported");
            var r=RenderTexture.GetTemporary(Math.Max(1,w),Math.Max(1,h),0,RenderTextureFormat.RGB111110Float,RenderTextureReadWrite.Linear);
            r.filterMode=FilterMode.Bilinear;r.wrapMode=TextureWrapMode.Clamp;return r;
        }
        void OnRenderImage(RenderTexture source,RenderTexture destination) { Render(source,destination); }
        public void Render(RenderTexture source,RenderTexture destination)
        {
            if(Material==null||Material.shader==null||!Material.shader.isSupported)
                throw new InvalidOperationException("Assign a supported prepared LegacyVisualPostProcess material");
            if(QualitySettings.activeColorSpace!=ColorSpace.Linear)
                throw new InvalidOperationException("Source HDR pipeline requires Linear project colour space");
            var temporary=new RenderTexture[9];
            try
            {
                Material.SetFloat("_Threshold",BloomThreshold);Material.SetFloat("_Weight",BloomWeight);
                Material.SetFloat("_TonemapEnabled",TonemapEnabled?1:0);
                RenderTexture hdr=source;
                // Original GamePostProcess places FXAA BEFORE bright extraction.
                if(FxaaEnabled){temporary[8]=RenderTexture.GetTemporary(source.width,source.height,0,RenderTextureFormat.ARGBHalf,RenderTextureReadWrite.Linear);temporary[8].filterMode=FilterMode.Bilinear;temporary[8].wrapMode=TextureWrapMode.Clamp;Graphics.Blit(source,temporary[8],Material,4);hdr=temporary[8];}
                int[] dx={4,4,8,16,32},dy={2,4,8,16,32};
                for(int i=0;i<5;i++)temporary[i]=Get(source.width/dx[i],source.height/dy[i]);
                Graphics.Blit(hdr,temporary[0],Material,0);
                for(int i=1;i<5;i++)
                {
                    Material.SetVector("_Offset",new Vector4(.5f/temporary[i].width,.5f/temporary[i].height,0,0));
                    Graphics.Blit(temporary[i-1],temporary[i],Material,1);
                }
                RenderTexture blur=temporary[4];
                for(int i=3;i>=1;i--)
                {
                    int slot=8-i;temporary[slot]=Get(temporary[i].width,temporary[i].height);
                    Material.SetTexture("_OtherTex",temporary[i]);
                    Material.SetVector("_Offset",new Vector4(.643135f/blur.width,.643135f/blur.height,0,0));
                    Graphics.Blit(blur,temporary[slot],Material,2);blur=temporary[slot];
                }
                Material.SetTexture("_OtherTex",blur);Graphics.Blit(hdr,destination,Material,3);
            }
            finally { Material.SetTexture("_OtherTex",null);foreach(var r in temporary)if(r!=null)RenderTexture.ReleaseTemporary(r); }
        }
    }
}
