// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Linq;
using MerchantKnights.Core;
using UnityEngine;

namespace MerchantKnights.Runtime
{
    // Source: scheme1/Orbit and Scene camera input. Coordinates passed here are physical pixels.
    public sealed class TownCameraRig:MonoBehaviour
    {
        public Camera Camera;
        public Vector3 Focus;
        public float Span=30,Yaw=30,Pitch=32,SideInset;
        public TownSceneSurface SceneSurface;
        public Vector2Int DisplaySizeOverride;
        private bool NativePixels=>SceneSurface&&SceneSurface.Active;
        public int DisplayWidth=>DisplaySizeOverride.x>0?DisplaySizeOverride.x:NativePixels?Screen.width:Camera.pixelWidth;
        public int DisplayHeight=>DisplaySizeOverride.y>0?DisplaySizeOverride.y:NativePixels?Screen.height:Camera.pixelHeight;
        public Ray PointerRay(Vector2 pixel)=>NativePixels?Camera.ViewportPointToRay(new Vector3(pixel.x/Mathf.Max(1,Screen.width),pixel.y/Mathf.Max(1,Screen.height),0)):Camera.ScreenPointToRay(pixel);
        public Vector3 DisplayPoint(Vector3 world)
        {
            if(!NativePixels)return Camera.WorldToScreenPoint(world);
            var point=Camera.WorldToViewportPoint(world);return new Vector3(point.x*Screen.width,point.y*Screen.height,point.z);
        }
        private double movingUntil;
        public bool Moving=>Time.realtimeSinceStartupAsDouble<movingUntil;
        private void MarkMoving()=>movingUntil=Time.realtimeSinceStartupAsDouble+.18;
        public void ApplySourceCamera(LuaTable selection)
        {
            var source=selection.Table("cameraFrame");Camera.transform.position=TownValues.Vector(selection.Table("cameraEye"));Camera.transform.rotation=Quaternion.LookRotation(-TownValues.Vector(source.Table("back")));
            Camera.nearClipPlane=TownValues.Number(selection.Get("nearClip"));Camera.farClipPlane=TownValues.Number(selection.Get("farClip"));
        }
        private static readonly float[] Stops={0,30,90,150,180,210,270,330};
        public void Apply()
        {
            Yaw=Mathf.Repeat(Yaw,360);Pitch=Mathf.Clamp(Pitch,25,75);
            float yaw=Yaw*Mathf.Deg2Rad,pitch=Pitch*Mathf.Deg2Rad;
            Vector3 right=new Vector3(-Mathf.Cos(yaw),0,Mathf.Sin(yaw));
            Vector3 back=new Vector3(Mathf.Cos(pitch)*Mathf.Sin(yaw),Mathf.Sin(pitch),Mathf.Cos(pitch)*Mathf.Cos(yaw));
            Vector3 target=Focus+right*(SideInset*.5f*Span/Mathf.Max(1,DisplayHeight));
            float radius=Mathf.Sqrt(2)*Mathf.Max(25,Span*1.4f);
            Camera.transform.position=target+back*radius;Camera.transform.rotation=Quaternion.LookRotation(-back);
            Camera.orthographic=true;Camera.orthographicSize=Span*.5f;Camera.nearClipPlane=.1f;Camera.farClipPlane=radius+Span*.8f+30;
        }
        private float Fit(Vector3 min,Vector3 max,out Vector3 center)
        {
            center=(min+max)*.5f;float yaw=Yaw*Mathf.Deg2Rad,pitch=Pitch*Mathf.Deg2Rad;
            var right=new Vector3(-Mathf.Cos(yaw),0,Mathf.Sin(yaw));var up=new Vector3(-Mathf.Sin(pitch)*Mathf.Sin(yaw),Mathf.Cos(pitch),-Mathf.Sin(pitch)*Mathf.Cos(yaw));
            float x0=float.PositiveInfinity,x1=float.NegativeInfinity,y0=float.PositiveInfinity,y1=float.NegativeInfinity;
            for(int i=0;i<8;i++){var delta=new Vector3((i&1)==0?min.x:max.x,(i&2)==0?min.y:max.y,(i&4)==0?min.z:max.z)-center;float x=Vector3.Dot(delta,right),y=Vector3.Dot(delta,up);x0=Mathf.Min(x0,x);x1=Mathf.Max(x1,x);y0=Mathf.Min(y0,y);y1=Mathf.Max(y1,y);}
            float aspect=(DisplayWidth-SideInset)/Mathf.Max(1,DisplayHeight);return Mathf.Max(6,y1-y0+2.2f,(x1-x0+2.2f)/Mathf.Max(.4f,aspect));
        }
        public void FocusBuilding(LuaTable row)
        {
            Vector3 origin=TownValues.Vector(row.Table("position"));
            if(!(row.Get("bounds")is LuaTable bounds)){Focus=origin+Vector3.up*.7f;Span=30;Apply();return;}
            Span=Fit(TownValues.Vector(bounds.Table("min")),TownValues.Vector(bounds.Table("max")),out var center);Focus=origin+center;Apply();
        }
        public void Overview(LuaTable buildings)
        {
            var min=new Vector3(float.PositiveInfinity,0,float.PositiveInfinity);var max=new Vector3(float.NegativeInfinity,0,float.NegativeInfinity);
            bool any=false;
            foreach(LuaTable row in buildings.Values)
            {
                if(row.Get("team")is string team&&team!="player")continue;
                var origin=TownValues.Vector(row.Table("position"));var bounds=row.Table("bounds");var lo=TownValues.Vector(bounds.Table("min"));var hi=TownValues.Vector(bounds.Table("max"));
                min.x=Mathf.Min(min.x,origin.x+lo.x);min.z=Mathf.Min(min.z,origin.z+lo.z);
                max.x=Mathf.Max(max.x,origin.x+hi.x);max.z=Mathf.Max(max.z,origin.z+hi.z);max.y=Mathf.Max(max.y,origin.y+hi.y);any=true;
            }
            if(!any)return;Span=Fit(min,max,out var center)*1.04f;Focus=center;Apply();
        }
        public void Step(int delta)
        {
            MarkMoving();
            int index=0;float gap=float.PositiveInfinity;
            for(int i=0;i<Stops.Length;i++){float d=Mathf.Abs(Mathf.DeltaAngle(Yaw,Stops[i]));if(d<gap){index=i;gap=d;}}
            Yaw=Stops[((index+delta)%Stops.Length+Stops.Length)%Stops.Length];Apply();
        }
        public void Rotate(Vector2 delta,float dpr){MarkMoving();Yaw-=delta.x/Mathf.Max(.5f,dpr)*.35f;Pitch-=delta.y/Mathf.Max(.5f,dpr)*.20f;Apply();}
        public void Zoom(float multiplier){MarkMoving();Span=Mathf.Clamp(Span*multiplier,6,250);Apply();}
        public Vector3? GroundPoint(Vector2 pixel,Func<double,double,double> ground)
        {
            var ray=PointerRay(pixel);if(Mathf.Abs(ray.direction.y)<1e-6)return null;
            var at=ray.origin+ray.direction*((Focus.y-ray.origin.y)/ray.direction.y);
            for(int i=0;i<8;i++)
            {
                var next=ray.origin+ray.direction*(((float)ground(at.x,at.z)-ray.origin.y)/ray.direction.y);
                if((next-at).magnitude<.001f)return next;at=next;
            }
            return at;
        }
        public void Pan(Vector2 from,Vector2 to,Func<double,double,double> ground)
        {
            var a=GroundPoint(from,ground);var b=GroundPoint(to,ground);if(!a.HasValue||!b.HasValue)return;
            MarkMoving();
            Focus+=new Vector3(a.Value.x-b.Value.x,0,a.Value.z-b.Value.z);Apply();
        }
        public LuaTable Snapshot()=>new LuaTable{{"focusX",(double)Focus.x},{"focusY",(double)Focus.y},{"focusZ",(double)Focus.z},{"span",(double)Span},{"yaw",(double)Yaw},{"pitch",(double)Pitch}};
        public void Restore(LuaTable value)
        {
            float Read(string key,float fallback)=>value.Get(key)==null?fallback:TownValues.Number(value.Get(key));
            Focus=new Vector3(Read("focusX",Focus.x),Read("focusY",Focus.y),Read("focusZ",Focus.z));Span=Read("span",Span);Yaw=Read("yaw",Yaw);Pitch=Read("pitch",Pitch);Apply();
        }
    }
}
