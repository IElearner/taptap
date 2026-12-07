// SPDX-License-Identifier: AGPL-3.0-only
using MerchantKnights.Core;
using UnityEngine;

namespace MerchantKnights.Runtime
{
    public sealed class TownCameraRig:MonoBehaviour
    {
        public Camera Camera;
        public Vector3 Focus;
        public float Span=30,Yaw=30,Pitch=32,SideInset;
        public void Apply()
        {
            float yaw=Yaw*Mathf.Deg2Rad,pitch=Mathf.Clamp(Pitch,25,75)*Mathf.Deg2Rad;
            Vector3 right=new Vector3(-Mathf.Cos(yaw),0,Mathf.Sin(yaw));
            Vector3 back=new Vector3(Mathf.Cos(pitch)*Mathf.Sin(yaw),Mathf.Sin(pitch),Mathf.Cos(pitch)*Mathf.Cos(yaw));
            Vector3 target=Focus+right*(SideInset*.5f*Span/Mathf.Max(1,Camera.pixelHeight));
            float radius=Mathf.Sqrt(2)*Mathf.Max(25,Span*1.4f);
            Camera.transform.position=target+back*radius;Camera.transform.rotation=Quaternion.LookRotation(-back);
            Camera.orthographic=true;Camera.orthographicSize=Span*.5f;Camera.nearClipPlane=.1f;Camera.farClipPlane=radius+Span*.8f+30;
        }
        public void FocusBuilding(LuaTable row)
        {
            Vector3 origin=TownValues.Vector(row.Table("position"));
            if(!(row.Get("bounds")is LuaTable bounds)){Focus=origin+Vector3.up*.7f;Span=30;Apply();return;}
            var min=TownValues.Vector(bounds.Table("min"));var max=TownValues.Vector(bounds.Table("max"));var center=(min+max)*.5f;
            float yaw=Yaw*Mathf.Deg2Rad,pitch=Pitch*Mathf.Deg2Rad;
            var right=new Vector3(-Mathf.Cos(yaw),0,Mathf.Sin(yaw));var up=new Vector3(-Mathf.Sin(pitch)*Mathf.Sin(yaw),Mathf.Cos(pitch),-Mathf.Sin(pitch)*Mathf.Cos(yaw));
            float x0=float.PositiveInfinity,x1=float.NegativeInfinity,y0=float.PositiveInfinity,y1=float.NegativeInfinity;
            for(int i=0;i<8;i++){var delta=new Vector3((i&1)==0?min.x:max.x,(i&2)==0?min.y:max.y,(i&4)==0?min.z:max.z)-center;float x=Vector3.Dot(delta,right),y=Vector3.Dot(delta,up);x0=Mathf.Min(x0,x);x1=Mathf.Max(x1,x);y0=Mathf.Min(y0,y);y1=Mathf.Max(y1,y);}
            Focus=origin+center;float aspect=(Camera.pixelWidth-SideInset)/Mathf.Max(1,Camera.pixelHeight);Span=Mathf.Max(6,y1-y0+2.2f,(x1-x0+2.2f)/Mathf.Max(.4f,aspect));Apply();
        }
    }
}
