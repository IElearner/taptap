// SPDX-License-Identifier: AGPL-3.0-only
using MerchantKnights.Core;
using UnityEngine;

namespace MerchantKnights.Runtime
{
    // SceneSurface renders the town at the original quality limit while the HUD
    // and pointer remain in native display pixels. Unity performs display encoding.
    public sealed class TownSceneSurface:MonoBehaviour
    {
        private Camera sceneCamera,presenter;
        private RenderTexture texture;
        private bool manualPresentation;
        internal void UseManualPresentation()
        {
            manualPresentation=true;
            if(presenter)presenter.enabled=false;
        }
        public bool Active=>texture!=null;
        public void Bind(Camera camera){sceneCamera=camera;}
        public void Apply(LuaTable selection)
        {
            int width=(int)selection.Integer("renderWidth"),height=(int)selection.Integer("renderHeight");
            // Native resolution needs no extra blit; source Size never upsamples.
            int displayWidth=selection.Get("displayWidth")==null?Screen.width:(int)TownValues.Number(selection.Get("displayWidth")),displayHeight=selection.Get("displayHeight")==null?Screen.height:(int)TownValues.Number(selection.Get("displayHeight"));
            bool limited=width<displayWidth||height<displayHeight;
            if(!limited){Release();return;}
            if(texture&&texture.width==width&&texture.height==height)return;
            Release();
            texture=new RenderTexture(width,height,24,RenderTextureFormat.ARGBHalf,RenderTextureReadWrite.Default){name="OriginalTownSceneSurface",filterMode=FilterMode.Bilinear,useMipMap=false};texture.Create();
            sceneCamera.targetTexture=texture;
            var node=new GameObject("TownSurfacePresenter");node.transform.SetParent(transform,false);presenter=node.AddComponent<Camera>();presenter.cullingMask=0;presenter.clearFlags=CameraClearFlags.Nothing;presenter.depth=sceneCamera.depth+1;presenter.allowHDR=false;
            presenter.enabled=!manualPresentation;
            node.AddComponent<TownSurfaceBlit>().Source=texture;
        }
        private void Release()
        {
            if(sceneCamera&&sceneCamera.targetTexture==texture)sceneCamera.targetTexture=null;
            if(presenter){presenter.enabled=false;Destroy(presenter.gameObject);presenter=null;}
            if(texture){texture.Release();Destroy(texture);texture=null;}
        }
        private void OnDestroy()=>Release();
    }
    public sealed class TownSurfaceBlit:MonoBehaviour
    {
        public RenderTexture Source;
        private void OnRenderImage(RenderTexture source,RenderTexture destination)=>Graphics.Blit(Source?Source:source,destination);
    }
}
