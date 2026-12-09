// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using UnityEngine;

namespace MerchantKnights.Runtime
{
    // View-owned surfaces and static prefabs only change through their view.
    // Index them in view space so camera motion never invalidates the tree.
    internal sealed class TownPickIndex
    {
        private struct Surface
        {
            public MeshFilter Filter;
            public Bounds Bounds;
            public int Order;
        }

        private struct Branch
        {
            public Bounds Bounds;
            public int Start, Count, Left, Right;
        }
        private struct Pose
        {
            public Vector3 Position, Scale;
            public Quaternion Rotation;
        }

        private sealed class SurfaceAxis : IComparer<Surface>
        {
            public int Axis;
            public int Compare(Surface first,Surface second)=>first.Bounds.center[Axis].CompareTo(second.Bounds.center[Axis]);
        }

        private static readonly Comparison<Surface> HierarchyOrder=(first,second)=>first.Order.CompareTo(second.Order);
        private readonly SurfaceAxis axis=new SurfaceAxis();
        private readonly List<MeshFilter> filters=new List<MeshFilter>();
        private readonly List<Surface> surfaces=new List<Surface>(), hits=new List<Surface>();
        private readonly List<Branch> branches=new List<Branch>();
        private Dictionary<Transform,Pose> poses;
        private bool dirty=true;

        internal void Invalidate()=>dirty=true;

        internal void SetPose(Transform node,Vector3 position,Quaternion rotation,Vector3 scale)
        {
            poses??=new Dictionary<Transform,Pose>();
            if(poses.TryGetValue(node,out var prior)&&prior.Position.Equals(position)&&prior.Rotation.Equals(rotation)&&prior.Scale.Equals(scale))return;
            poses[node]=new Pose{Position=position,Rotation=rotation,Scale=scale};
            node.localPosition=position;node.localRotation=rotation;node.localScale=scale;
            Invalidate();
        }

        internal void RemovePose(Transform node){poses?.Remove(node);Invalidate();}

        internal void Collect(Transform view,Ray worldRay,List<MeshFilter> result)
        {
            if(dirty)Rebuild(view);
            if(branches.Count==0)return;
            hits.Clear();
            Query(0,LocalRay(view,worldRay));
            // The original picker keeps the first filter on equal hit depths.
            hits.Sort(HierarchyOrder);
            foreach(var hit in hits)result.Add(hit.Filter);
            hits.Clear();
        }

        private void Rebuild(Transform view)
        {
            view.GetComponentsInChildren(false,filters);
            surfaces.Clear();branches.Clear();
            var inverse=view.worldToLocalMatrix;
            for(int i=0;i<filters.Count;i++)
            {
                var filter=filters[i];var mesh=filter.sharedMesh;
                if(mesh)surfaces.Add(new Surface{Filter=filter,Order=i,Bounds=TransformBounds(mesh.bounds,inverse*filter.transform.localToWorldMatrix)});
            }
            filters.Clear();
            if(surfaces.Count>0)Build(0,surfaces.Count);
            dirty=false;
        }

        private int Build(int start,int count)
        {
            Bounds bounds=surfaces[start].Bounds;
            for(int i=start+1;i<start+count;i++)bounds.Encapsulate(surfaces[i].Bounds);
            int index=branches.Count;
            branches.Add(new Branch{Bounds=bounds,Start=start,Count=count});
            if(count<=8)return index;
            var size=bounds.size;
            axis.Axis=size.x>=size.y&&size.x>=size.z?0:size.y>=size.z?1:2;
            surfaces.Sort(start,count,axis);
            int half=count/2,left=Build(start,half),right=Build(start+half,count-half);
            branches[index]=new Branch{Bounds=bounds,Left=left,Right=right};
            return index;
        }

        private void Query(int index,Ray ray)
        {
            var branch=branches[index];
            if(!branch.Bounds.IntersectRay(ray))return;
            if(branch.Count==0){Query(branch.Left,ray);Query(branch.Right,ray);return;}
            for(int i=branch.Start;i<branch.Start+branch.Count;i++)
            {
                var surface=surfaces[i];
                if(surface.Filter&&surface.Bounds.IntersectRay(ray))hits.Add(surface);
            }
        }

        internal static Ray LocalRay(Transform transform,Ray ray)
        {
            var inverse=transform.worldToLocalMatrix;
            return new Ray(inverse.MultiplyPoint3x4(ray.origin),inverse.MultiplyVector(ray.direction));
        }

        internal static Bounds TransformBounds(Bounds bounds,Matrix4x4 matrix)
        {
            var e=bounds.extents;
            var extent=new Vector3(
                Mathf.Abs(matrix.m00)*e.x+Mathf.Abs(matrix.m01)*e.y+Mathf.Abs(matrix.m02)*e.z,
                Mathf.Abs(matrix.m10)*e.x+Mathf.Abs(matrix.m11)*e.y+Mathf.Abs(matrix.m12)*e.z,
                Mathf.Abs(matrix.m20)*e.x+Mathf.Abs(matrix.m21)*e.y+Mathf.Abs(matrix.m22)*e.z);
            var result=new Bounds(matrix.MultiplyPoint3x4(bounds.center),2*extent);
            result.Expand(.002f);
            return result;
        }
    }
}
