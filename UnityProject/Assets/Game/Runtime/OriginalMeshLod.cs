// SPDX-License-Identifier: AGPL-3.0-only
using System;
using UnityEngine;
namespace MerchantKnights.Runtime
{
 // UrhoX Camera::GetLodDistance and StaticModelGroup::UpdateBatches.
 // The original orthographic camera's orthoSize is the full vertical span.
 public static class OriginalMeshLod
 {
  public static Bounds TransformBounds(Bounds source,Matrix4x4 transform)
  {
   var c=transform.MultiplyPoint3x4(source.center);var e=source.extents;
   return new Bounds(c,new Vector3(Mathf.Abs(transform.m00)*e.x+Mathf.Abs(transform.m01)*e.y+Mathf.Abs(transform.m02)*e.z,Mathf.Abs(transform.m10)*e.x+Mathf.Abs(transform.m11)*e.y+Mathf.Abs(transform.m12)*e.z,Mathf.Abs(transform.m20)*e.x+Mathf.Abs(transform.m21)*e.y+Mathf.Abs(transform.m22)*e.z)*2);
  }
  public static Bounds GroupBounds(Bounds source,Matrix4x4[] enabledInstances,Matrix4x4 root)
  {
   if(enabledInstances.Length==0)throw new ArgumentException("Original group has no enabled instances");
   var result=TransformBounds(source,root*enabledInstances[0]);
   // Zero-scale nodes are still enabled original instances and affect the union.
   for(int i=1;i<enabledInstances.Length;i++)result.Encapsulate(TransformBounds(source,root*enabledInstances[i]));return result;
  }
  public static float Distance(bool orthographic,float fullOrthoSpan,float distance,Bounds worldBounds,float drawableBias=1,float cameraBias=1,float zoom=1)
  {
   var size=worldBounds.size;const float third=1f/3f;
   float scale=size.x*third+size.y*third+size.z*third;
   float divisor=Mathf.Max(cameraBias*drawableBias*scale*zoom,.000001f);
   return (orthographic?fullOrthoSpan:distance)/divisor;
  }
  public static int Level(float distance,float[] sourceDistances)
  {
   if(sourceDistances.Length==0)throw new ArgumentException("Original geometry has no LODs");
   int level=1;while(level<sourceDistances.Length&&distance>sourceDistances[level])level++;return level-1;
  }
 }
}
