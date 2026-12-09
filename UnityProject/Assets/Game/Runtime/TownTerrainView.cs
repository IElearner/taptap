// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using MerchantKnights.Core;
using UnityEngine;
using UnityEngine.Rendering;

namespace MerchantKnights.Runtime
{
    public sealed class TownTerrainView:MonoBehaviour
    {
        [Serializable]private sealed class Parameters{public float[] MatDiffColor,MatSpecColor,MatEmissiveColor;}
        [Serializable]private sealed class Descriptor{public string path,technique;public bool vertexColor;public Parameters parameters;}
        private readonly Dictionary<string,GameObject> chunks=new Dictionary<string,GameObject>();
        private readonly Dictionary<string,Material> materials=new Dictionary<string,Material>();
        private readonly Dictionary<Material,string> materialPaths=new Dictionary<Material,string>();
        private TownAssetCatalog catalog;private TownAssetStore store;
        private TownPickIndex pickIndex;
        // Each recorded surface is a single immutable submesh. Only surfaces
        // reached by a pointer ray need triangle block bounds.
        internal const int PickBlockSize=32*3;
        private Dictionary<Mesh,Bounds[]> pickBlocks;
        public bool RemoveDisabledChunks;
        public int ChunkCount=>chunks.Count;
        public int VertexCount{get;private set;}
        public void Bind(TownAssetCatalog source,TownAssetStore assets,bool indexPicking=false)
        {
            catalog=source;store=assets;
            if(indexPicking){pickIndex=new TownPickIndex();pickBlocks=new Dictionary<Mesh,Bounds[]>();}
        }
        internal void CollectPickMeshes(Ray ray,List<MeshFilter> result)=>pickIndex.Collect(transform,ray,result);
        internal Bounds[] PickBlocks(Mesh mesh,List<Vector3> points,List<int> triangles)
        {
            if(pickBlocks==null||!pickBlocks.TryGetValue(mesh,out var bounds))return null;
            if(bounds!=null)return bounds;
            bounds=new Bounds[(triangles.Count+PickBlockSize-1)/PickBlockSize];
            for(int i=0;i<bounds.Length;i++)
            {
                int start=i*PickBlockSize,end=Math.Min(start+PickBlockSize,triangles.Count);
                var min=points[triangles[start]];var max=min;
                for(int j=start+1;j<end;j++)
                {
                    var point=points[triangles[j]];min=Vector3.Min(min,point);max=Vector3.Max(max,point);
                }
                var block=new Bounds();block.SetMinMax(min,max);block.Expand(.002f);bounds[i]=block;
            }
            pickBlocks[mesh]=bounds;
            return bounds;
        }
        private static Vector4 V(float[] a)=>new Vector4(a[0],a[1],a[2],a.Length>3?a[3]:0);
        private Material Material(string json)
        {
            if(materials.TryGetValue(json,out var existing))return existing;
            var d=JsonUtility.FromJson<Descriptor>(json);Material result;
            result=new Material(store.Load<Material>(catalog.Material(string.IsNullOrEmpty(d.path)?(d.technique!=null&&d.technique.Contains("NoTextureUnlit")?"@NoTextureUnlit":"@NoTexture"):d.path)));
            if(d.vertexColor)result.SetFloat("_UseVertexColor",1);
            if(d.parameters?.MatDiffColor!=null)result.SetVector("_MatDiffColor",V(d.parameters.MatDiffColor));
            if(d.parameters?.MatSpecColor!=null){result.SetVector("_MatSpecColor",V(d.parameters.MatSpecColor));result.SetVector("_SpecColor",V(d.parameters.MatSpecColor));}
            if(d.parameters?.MatEmissiveColor!=null)result.SetVector("_MatEmissiveColor",V(d.parameters.MatEmissiveColor));
            materials.Add(json,result);materialPaths[result]=d.path;return result;
        }
        public bool Apply(byte[] stream)
        {
            var changes=RecordedGeometry.Decode(stream);
            if(changes.Length>0)pickIndex?.Invalidate();
            foreach(var chunk in changes)
            {
                if(!chunk.Enabled&&RemoveDisabledChunks)
                {
                    if(chunks.TryGetValue(chunk.Name,out var removed))
                    {
                        removed.SetActive(false);removed.transform.SetParent(null,false);
                        foreach(var filter in removed.GetComponentsInChildren<MeshFilter>(true))if(filter.sharedMesh)
                        {
                            VertexCount-=filter.sharedMesh.vertexCount;
                            pickBlocks?.Remove(filter.sharedMesh);
                            if(Application.isPlaying)Destroy(filter.sharedMesh);else DestroyImmediate(filter.sharedMesh);
                        }
                        if(Application.isPlaying)Destroy(removed);else DestroyImmediate(removed);chunks.Remove(chunk.Name);
                    }
                    continue;
                }
                if(!chunks.TryGetValue(chunk.Name,out var root)){root=new GameObject(chunk.Name);root.transform.SetParent(transform,false);chunks.Add(chunk.Name,root);}
                root.SetActive(chunk.Enabled);if(!chunk.Enabled)continue;
                foreach(var old in root.GetComponentsInChildren<MeshFilter>(true))
                {
                    VertexCount-=old.sharedMesh.vertexCount;
                    pickBlocks?.Remove(old.sharedMesh);
                    if(Application.isPlaying){old.gameObject.SetActive(false);old.transform.SetParent(null,false);Destroy(old.sharedMesh);Destroy(old.gameObject);}else{DestroyImmediate(old.sharedMesh);DestroyImmediate(old.gameObject);}
                }
                foreach(var group in chunk.Groups)
                {
                    if(group.Count==0)continue;
                    var material=Material(group.MaterialJson);bool procedural=material.shader.name=="MerchantKnights/RiverWater"||material.shader.name=="MerchantKnights/StoneRoad";
                    var points=new Vector3[group.Count];var normals=new Vector3[group.Count];var colors=new Color[group.Count];var uv=new Vector2[group.Count];var tangents=new Vector4[group.Count];var triangles=new int[group.Count];
                    for(int i=0;i<group.Count;i++)
                    {
                        int a=i*16;var v=group.Vertices;
                        points[i]=new Vector3(v[a],v[a+1],v[a+2]);normals[i]=new Vector3(v[a+3],v[a+4],v[a+5]);colors[i]=new Color(v[a+6],v[a+7],v[a+8],v[a+9]);
                        uv[i]=new Vector2(v[a+10],procedural?v[a+11]:1-v[a+11]);tangents[i]=new Vector4(v[a+12],v[a+13],v[a+14],procedural?v[a+15]:-v[a+15]);triangles[i]=i;
                    }
                    var mesh=new Mesh{name=chunk.Name,indexFormat=group.Count>65535?IndexFormat.UInt32:IndexFormat.UInt16};
                    mesh.vertices=points;mesh.normals=normals;mesh.colors=colors;mesh.uv=uv;mesh.tangents=tangents;mesh.triangles=triangles;mesh.RecalculateBounds();
                    pickBlocks?.Add(mesh,null);
                    var node=new GameObject("Surface");node.transform.SetParent(root.transform,false);node.AddComponent<MeshFilter>().sharedMesh=mesh;
                    var renderer=node.AddComponent<MeshRenderer>();renderer.sharedMaterial=material;
                    renderer.shadowCastingMode=chunk.CastShadows&&!procedural?ShadowCastingMode.On:ShadowCastingMode.Off;
                    VertexCount+=group.Count;
                }
            }
            return changes.Length>0;
        }
        public void SetAtmosphere(float time,Vector3 light,float cloud)
        {
            foreach(var material in materials.Values)
            {
                if(material.HasProperty("_RiverTime")){material.SetFloat("_RiverTime",time);material.SetVector("_WaterLight",light);material.SetFloat("_CloudCover",cloud);}
                if(material.HasProperty("_RoadLight"))material.SetVector("_RoadLight",light);
            }
        }
        public void ApplySourceParameters(LuaTable descriptors)
        {
            foreach(var pair in materialPaths)
            {
                if(pair.Value==null||!(descriptors.Get(pair.Value)is LuaTable descriptor)||!(descriptor.Get("parameters")is LuaTable parameters))continue;
                foreach(var entry in parameters)
                {
                    string key=(string)entry.Key;
                    string property=key=="river_time"?"_RiverTime":key=="water_light"?"_WaterLight":key=="cloud_cover"?"_CloudCover":key=="road_light"?"_RoadLight":"_"+key;
                    if(!pair.Key.HasProperty(property))continue;
                    if(entry.Value is LuaTable vector)
                    {
                        float n(long index)=>vector.TryGetValue(index,out var value)?TownValues.Number(value):0;
                        pair.Key.SetVector(property,new Vector4(n(1),n(2),n(3),n(4)));
                    }
                    else pair.Key.SetFloat(property,TownValues.Number(entry.Value));
                }
            }
        }
        private void OnDestroy()
        {
            foreach(var mesh in GetComponentsInChildren<MeshFilter>(true))if(mesh.sharedMesh){if(Application.isPlaying)Destroy(mesh.sharedMesh);else DestroyImmediate(mesh.sharedMesh);}
            foreach(var material in materials.Values){if(Application.isPlaying)Destroy(material);else DestroyImmediate(material);}
        }
    }
}
