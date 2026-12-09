// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using MerchantKnights.Core;
using UnityEngine;

namespace MerchantKnights.Runtime
{
    // Native pointer projection only. Placement, costs, path strokes and orders run in NormalPlay.
    public sealed class TownInteraction:MonoBehaviour
    {
        public TownSession Session;
        public OriginalTownInterface Interface;
        public bool StrokeMode=>Interface.Extra.Get("strokeMode")is bool value&&value;
        public bool Placement=>Interface.Extra.Get("placement")is LuaTable;
        private TownTerrainView guides;
        private readonly List<MeshFilter> hitFilters=new List<MeshFilter>();
        private readonly List<MeshFilter> branchFilters=new List<MeshFilter>();
        private readonly List<Vector3> hitVertices=new List<Vector3>();
        private readonly List<int> hitTriangles=new List<int>();
        public void Initialize()
        {
            if(guides)Destroy(guides.gameObject);
            guides=new GameObject("OriginalPlacementGuides").AddComponent<TownTerrainView>();guides.transform.SetParent(transform,false);
            guides.RemoveDisabledChunks=true;guides.Bind(Resources.Load<TownAssetCatalog>("Town/catalog"),new TownAssetStore());
        }
        private void LateUpdate()
        {
            if(!Session||!Session.Ready||!Interface.enabled)return;
            if(Interface.Extra.Get("followUnit")is long id&&Session.PoseFrame.Table("units").TryGetValue(id,out var value)&&value is LuaTable row)
            {Session.CameraRig.Focus=TownValues.Vector(row.Table("position"))+Vector3.up*.85f;Session.CameraRig.Apply();}
            Interface.UpdateThoughts();
        }
        public void Draw()=>guides.Apply(Session.Widgets.TownGeometry());
        public void Pointer(string kind,Vector2 point)
        {
            if(kind=="endStroke"||kind=="cancelStroke"){Interface.ApplyPointer(kind,0,0,null,0);return;}
            var at=Session.CameraRig.GroundPoint(point,Session.Authority.Ground);if(!at.HasValue)return;
            string hitKind=null;long id=0;
            if(kind=="select"||kind=="rightClick")Hit(point,out hitKind,out id);
            float cell=TownValues.Number(Interface.Extra.Get("cell"));
            Interface.ApplyPointer(kind,at.Value.x/cell,at.Value.z/cell,hitKind,id);
        }
        private void Hit(Vector2 point,out string kind,out long id)
        {
            kind=null;id=0;var ray=Session.CameraRig.PointerRay(point);float nearest=float.PositiveInfinity;
            // Original Scene uses triangle raycasts, including occlusion by other geometry.
            CollectPickFilters(Session.transform,ray);
            foreach(var filter in hitFilters)
            {
                var mesh=filter.sharedMesh;
                if(!filter.gameObject.activeInHierarchy||!mesh||!mesh.isReadable)continue;
                var renderer=filter.GetComponent<Renderer>();if(renderer&&!renderer.enabled)continue;
                var transform=filter.transform;
                var localRay=TownPickIndex.LocalRay(transform,ray);
                if(!mesh.bounds.IntersectRay(localRay))continue;
                var matrix=transform.localToWorldMatrix;
                mesh.GetVertices(hitVertices);
                for(int submesh=0;submesh<mesh.subMeshCount;submesh++)
                {
                    mesh.GetTriangles(hitTriangles,submesh);
                    var blocks=submesh==0&&Session.Terrain?Session.Terrain.PickBlocks(mesh,hitVertices,hitTriangles):null;
                    for(int t=0;t<hitTriangles.Count;t+=3)
                    {
                        if(blocks!=null&&t%TownTerrainView.PickBlockSize==0&&!blocks[t/TownTerrainView.PickBlockSize].IntersectRay(localRay))
                        {t+=TownTerrainView.PickBlockSize-3;continue;}
                        var a=matrix.MultiplyPoint3x4(hitVertices[hitTriangles[t]]);
                        var b=matrix.MultiplyPoint3x4(hitVertices[hitTriangles[t+1]]);
                        var c=matrix.MultiplyPoint3x4(hitVertices[hitTriangles[t+2]]);
                        if(!Intersect(ray,a,b,c,out float depth)||depth>=nearest)continue;
                        nearest=depth;kind=null;id=0;
                        for(var node=transform;node&&node!=Session.transform;node=node.parent)
                        {
                            if(BuildingId(node.name,out id)){kind="building";break;}
                            if(node.name.StartsWith("Unit-",StringComparison.Ordinal)&&long.TryParse(node.name.Substring(5),out id)){kind="unit";break;}
                            if(DepositId(node.name,out id)){kind="resource";break;}
                        }
                    }
                }
            }
            hitFilters.Clear();
            float score=float.PositiveInfinity;
            foreach(var pair in Session.PoseFrame.Table("units"))
            {
                var row=(LuaTable)pair.Value;if(row.Get("visible")is bool visible&&!visible)continue;
                var p=TownValues.Vector(row.Table("position"));
                var feet=Session.CameraRig.DisplayPoint(p+Vector3.up*.2f);var head=Session.CameraRig.DisplayPoint(p+Vector3.up*1.65f);
                Vector2 a=feet,b=head,d=b-a;float t=Mathf.Clamp01(Vector2.Dot(point-a,d)/Mathf.Max(1,d.sqrMagnitude));float distance=(point-a-d*t).sqrMagnitude;
                float radius=Mathf.Max(8,Screen.height/Session.CameraRig.Span*.42f);radius=Mathf.Max(8,radius);
                float depth=Vector3.Dot(p+Vector3.up*.9f-ray.origin,ray.direction);
                if(depth>0&&distance<=radius*radius&&nearest+1.2f>=depth&&distance<score){score=distance;kind="unit";id=(long)pair.Key;}
            }
        }
        private void CollectPickFilters(Transform root,Ray ray)
        {
            hitFilters.Clear();
            if(root.TryGetComponent<MeshFilter>(out var ownFilter))hitFilters.Add(ownFilter);
            var terrain=Session.Terrain;var terrainRoot=terrain?terrain.transform:null;
            var deposits=Session.DepositView;var depositRoot=deposits?deposits.transform:null;
            var environment=Session.EnvironmentView;var environmentRoot=environment?environment.transform:null;
            for(int i=0;i<root.childCount;i++)
            {
                var child=root.GetChild(i);
                if(!child.gameObject.activeInHierarchy)continue;
                if(child==terrainRoot)terrain.CollectPickMeshes(ray,hitFilters);
                else if(child==depositRoot)deposits.CollectPickMeshes(ray,hitFilters);
                else if(child==environmentRoot)environment.CollectPickMeshes(ray,hitFilters);
                else if(child.TryGetComponent<TownBuildingView>(out var building))
                {
                    if(child.TryGetComponent<MeshFilter>(out var filter))hitFilters.Add(filter);
                    for(int j=0;j<child.childCount;j++)
                    {
                        var part=child.GetChild(j);
                        if(part.gameObject.activeInHierarchy&&building.MayHitExterior(part,ray))AppendBranch(part);
                    }
                }
                else AppendBranch(child);
            }
        }
        private void AppendBranch(Transform root)
        {
            root.GetComponentsInChildren(false,branchFilters);
            hitFilters.AddRange(branchFilters);
            branchFilters.Clear();
        }
        private static bool BuildingId(string name,out long id)
        {
            // Procedural site chunks retain their source node path; mesh-prefab
            // ancestors retain Building-ID directly. Both identify the original building.
            int start=name.StartsWith("Building-",StringComparison.Ordinal)?9:name.IndexOf("/Building-",StringComparison.Ordinal)+10;
            if(start<10&&!name.StartsWith("Building-",StringComparison.Ordinal)){id=0;return false;}
            int end=start;while(end<name.Length&&name[end]>='0'&&name[end]<='9')end++;
            return long.TryParse(name.Substring(start,end-start),System.Globalization.NumberStyles.None,System.Globalization.CultureInfo.InvariantCulture,out id);
        }
        private static bool DepositId(string name,out long id)
        {
            // The Unity geometry recorder flattens the original Deposit_ID
            // ancestor into the mesh's slash-delimited node name.
            int start=0;
            if(!name.StartsWith("Deposit_",StringComparison.Ordinal))
            {
                int segment=name.IndexOf("/Deposit_",StringComparison.Ordinal);
                if(segment<0){id=0;return false;}
                start=segment+1;
            }
            start+=8;
            int end=name.IndexOf('/',start);
            if(end<0)end=name.Length;
            return long.TryParse(name.AsSpan(start,end-start),System.Globalization.NumberStyles.None,System.Globalization.CultureInfo.InvariantCulture,out id);
        }
        private static bool Intersect(Ray ray,Vector3 a,Vector3 b,Vector3 c,out float distance)
        {
            var edge=b-a;var other=c-a;var cross=Vector3.Cross(ray.direction,other);float det=Vector3.Dot(edge,cross);distance=0;
            if(Mathf.Abs(det)<1e-8f)return false;float inverse=1/det;var relative=ray.origin-a;float u=Vector3.Dot(relative,cross)*inverse;if(u<0||u>1)return false;
            var q=Vector3.Cross(relative,edge);float v=Vector3.Dot(ray.direction,q)*inverse;if(v<0||u+v>1)return false;
            distance=Vector3.Dot(other,q)*inverse;return distance>=0;
        }
    }
}
