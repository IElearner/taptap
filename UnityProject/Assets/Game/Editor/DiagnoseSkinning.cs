// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.IO;
using System.Linq;
using MerchantKnights.Runtime;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;

namespace MerchantKnights.Editor
{
    public static class DiagnoseSkinning
    {
        public static void Run()
        {
            PrepareTownCatalog.Run();EditorSceneManager.NewScene(NewSceneSetup.EmptyScene,NewSceneMode.Single);
            var session=new GameObject("SkinningDiagnostic").AddComponent<TownSession>();session.AutoStart=false;session.BundledReview=true;session.InitializeSynchronously();
            var actor=session.transform.Find("Unit-635");var model=actor.GetComponent<UrhoImportedModel>();var skin=actor.GetComponentsInChildren<SkinnedMeshRenderer>().First();var foot=model.Bones.Single(x=>x.name=="mixamorig:LeftFoot");
            var bones=skin.bones;bool identical=bones.Length==model.Bones.Length&&bones.Select((b,i)=>b==model.Bones[i]&&b.IsChildOf(actor)).All(x=>x);
            Debug.Log("SKIN_DIAG identity="+identical+" renderer="+skin.GetInstanceID()+" foot="+foot.GetInstanceID()+" updateOffscreen="+skin.updateWhenOffscreen+" forceProperty="+typeof(SkinnedMeshRenderer).GetProperty("forceMatrixRecalculationPerRender"));
            foreach(var item in session.GetComponentsInChildren<Renderer>())if(!item.transform.IsChildOf(actor))item.enabled=false;
            var camera=new GameObject("DiagnosticCamera").AddComponent<Camera>();camera.clearFlags=CameraClearFlags.SolidColor;camera.backgroundColor=new Color(.15f,.15f,.15f);camera.orthographic=true;camera.orthographicSize=1.5f;
            string output=Path.GetFullPath(Path.Combine(Application.dataPath,"../../../Captures/SkinningDiagnostic"));Directory.CreateDirectory(output);
            var target=RenderTexture.GetTemporary(640,640,24);var image=new Texture2D(640,640,TextureFormat.RGB24,false);var mesh=new Mesh();Vector3[] first=null;Quaternion initial=foot.localRotation;
            try
            {
                camera.targetTexture=target;
                for(int step=0;step<3;step++)
                {
                    if(step>0)for(int i=0;i<7;i++)session.Advance(1d/30);
                    camera.transform.position=actor.position+new Vector3(3,1.8f,3);camera.transform.LookAt(actor.position+Vector3.up*.85f);
                    camera.Render();RenderTexture.active=target;image.ReadPixels(new Rect(0,0,640,640),0,0);image.Apply();File.WriteAllBytes(Path.Combine(output,"render-"+step+".png"),image.EncodeToPNG());
                    if(step==1)
                    {
                        foreach(var renderer in actor.GetComponentsInChildren<SkinnedMeshRenderer>())renderer.forceMatrixRecalculationPerRender=true;
                        camera.Render();RenderTexture.active=target;image.ReadPixels(new Rect(0,0,640,640),0,0);image.Apply();File.WriteAllBytes(Path.Combine(output,"render-1-forced.png"),image.EncodeToPNG());
                    }
                    skin.BakeMesh(mesh);var vertices=mesh.vertices;if(first==null)first=vertices;float max=0;for(int i=0;i<vertices.Length;i++)max=Mathf.Max(max,(vertices[i]-first[i]).magnitude);
                    Debug.Log("SKIN_DIAG step="+step+" frame="+Time.frameCount+" footDelta="+Quaternion.Angle(initial,foot.localRotation)+" bakedVertexMaxDelta="+max+" visible="+skin.isVisible);
                }
            }
            finally{camera.targetTexture=null;RenderTexture.active=null;RenderTexture.ReleaseTemporary(target);UnityEngine.Object.DestroyImmediate(image);UnityEngine.Object.DestroyImmediate(mesh);UnityEngine.Object.DestroyImmediate(session.gameObject);}
        }
    }
}
