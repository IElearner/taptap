// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using UnityEngine;

namespace MerchantKnights.Runtime
{
    public sealed class TownInput:MonoBehaviour
    {
        public TownSession Session;
        public TownCameraRig Rig;
        public float InputScale=1;
        public Func<Vector2,bool> OverInterface;
        public event Action<Vector2> Selected;
        private int button=-1;private Vector2 previous,start;private float distance;
        private bool road;
        private TownInteraction Interaction=>Session.InterfaceView?Session.InterfaceView.Interaction:null;
        private bool World(Vector2 point)=>OverInterface==null||!OverInterface(point);
        private void Update()
        {
            if(!Session||!Session.Ready||Session.Failure!=null||!Rig)return;
            if(Input.touchCount>0||fingers.Count>0){TouchInput();return;}
            var point=(Vector2)Input.mousePosition;
            if(World(point))
            {
                float wheel=Input.mouseScrollDelta.y;if(wheel!=0){if(Interaction)Interaction.Pointer("endStroke",point);Rig.Zoom(wheel>0?.87f:1.15f);}
                if(Input.GetMouseButtonDown(0)||Input.GetMouseButtonDown(1)){button=Input.GetMouseButtonDown(0)?0:1;previous=start=point;distance=0;road=button==0&&Interaction&&Interaction.StrokeMode;if(road)Interaction.Pointer("startStroke",point);}
            }
            if(button>=0)
            {
                var delta=point-previous;distance+=Mathf.Abs(delta.x)+Mathf.Abs(delta.y);
                if(delta.sqrMagnitude>0){if(road){if(World(point))Interaction.Pointer("extendStroke",point);}else if(button==0)Pan(previous,point);else Rig.Rotate(delta,InputScale);previous=point;}
                if(Input.GetMouseButtonUp(button)){
                    if(road){if(World(point))Interaction.Pointer("extendStroke",point);Interaction.Pointer("endStroke",point);}
                    else if(distance<8&&World(point)){if(Interaction)Interaction.Pointer(button==0?"select":"rightClick",start);else if(button==0)Selected?.Invoke(start);}
                    button=-1;road=false;
                }
            }
            if(Interaction&&Interaction.Placement&&!road&&World(point))Interaction.Pointer("preview",point);
            if(Session.InterfaceView)return;
            // The original interface dispatches all keyboard shortcuts, regardless of pointer position.
            if(!World(point))return;
            if(Input.GetKeyDown(KeyCode.Q))Rig.Step(-1);if(Input.GetKeyDown(KeyCode.E))Rig.Step(1);
            if(Input.GetKeyDown(KeyCode.Space))Session.SetPaused(!Session.Paused);
            if(Input.GetKeyDown(KeyCode.F5)){if(Session.InterfaceView)Session.InterfaceView.QuickSave();else Session.Save("quick");}
        }
        private void Pan(Vector2 from,Vector2 to)
        {
            if(from==to)return;
            if(Session.InterfaceView)Session.InterfaceView.Invoke("cameraPan");
            Rig.Pan(from,to,Session.Authority.Ground);
        }
        private sealed class Finger{public Vector2 Point;public float Distance;public bool World,Road,Pinched;}
        private readonly Dictionary<int,Finger> fingers=new Dictionary<int,Finger>();
        private int pairA=-1,pairB=-1;private Vector2 pairPointA,pairPointB;
        private static readonly Func<int,Touch> InputTouch=Input.GetTouch;
        private void TouchInput()=>ProcessTouches(Input.touchCount,InputTouch);
        private void ProcessTouches(int count,Func<int,Touch> readTouch)
        {
            var ended=new List<int>();
            for(int i=0;i<count;i++)
            {
                var touch=readTouch(i);var point=touch.position;
                if(touch.phase==TouchPhase.Canceled){CancelFinger(touch.fingerId);continue;}
                if(touch.phase==TouchPhase.Began)
                {
                    if(road&&Interaction)Interaction.Pointer("endStroke",point);button=-1;road=false;
                    bool overlap=fingers.Count>0;var finger=new Finger{Point=point,World=World(point)};fingers[touch.fingerId]=finger;
                    if(Interaction&&Interaction.StrokeMode)
                    {
                        if(overlap){Interaction.Pointer("endStroke",point);foreach(var f in fingers.Values)f.Pinched=true;}
                        else if(finger.World){finger.Road=true;Interaction.Pointer("startStroke",point);}
                    }
                }
                if(!fingers.TryGetValue(touch.fingerId,out var value))continue;
                var delta=point-value.Point;bool other=false;foreach(var entry in fingers)if(entry.Key!=touch.fingerId&&entry.Value.World)other=true;
                if(value.Road){if(!value.Pinched&&!other&&World(point)&&Interaction)Interaction.Pointer("extendStroke",point);}
                else if(!other&&value.World&&!(value.Pinched&&Interaction&&Interaction.StrokeMode))Pan(value.Point,point);
                value.Distance+=Mathf.Abs(delta.x)+Mathf.Abs(delta.y);value.Point=point;
                if(touch.phase==TouchPhase.Ended)ended.Add(touch.fingerId);
            }
            var ids=new List<int>();foreach(var entry in fingers)if(entry.Value.World)ids.Add(entry.Key);ids.Sort();
            if(ids.Count>=2)
            {
                int a=ids[0],b=ids[1];var pa=fingers[a].Point;var pb=fingers[b].Point;fingers[a].Pinched=fingers[b].Pinched=true;
                if(pairA==a&&pairB==b)
                {
                    float oldDistance=(pairPointB-pairPointA).magnitude,nextDistance=(pb-pa).magnitude;
                    if(Mathf.Min(oldDistance,nextDistance)>=12*Mathf.Max(.5f,InputScale))
                    {
                        if(Interaction&&Interaction.StrokeMode)Pan((pairPointA+pairPointB)*.5f,(pa+pb)*.5f);
                        Rig.Zoom(Mathf.Clamp(oldDistance/nextDistance,.5f,2));
                    }
                }
                pairA=a;pairB=b;pairPointA=pa;pairPointB=pb;
            }
            foreach(int id in ended)
            {
                if(!fingers.TryGetValue(id,out var value))continue;
                if(value.Road){if(!value.Pinched&&Interaction)Interaction.Pointer("endStroke",value.Point);}
                else if(value.World&&!value.Pinched&&value.Distance<10&&Interaction)Interaction.Pointer("select",value.Point);
                fingers.Remove(id);if(pairA==id||pairB==id){pairA=pairB=-1;}
            }
            if(fingers.Count<2)pairA=pairB=-1;
        }
        private void CancelFinger(int id)
        {
            if(!fingers.ContainsKey(id))return;
            foreach(var value in fingers.Values)
            {
                if(value.Road)CancelStroke();
                value.Road=false;value.Pinched=true;
            }
            fingers.Remove(id);pairA=pairB=-1;
        }
        private void CancelStroke()
        {
            if(Session&&Session.Ready&&Session.Widgets!=null&&Interaction)Interaction.Pointer("cancelStroke",Vector2.zero);
        }
        private void ResetGestures()
        {
            bool hasStroke=road;
            foreach(var finger in fingers.Values)hasStroke|=finger.Road;
            if(hasStroke)CancelStroke();
            button=-1;road=false;fingers.Clear();pairA=pairB=-1;
        }
        private void OnApplicationFocus(bool focused){if(!focused)ResetGestures();}
        private void OnApplicationPause(bool paused){if(paused)ResetGestures();}
        private void OnDisable()=>ResetGestures();
    }
}
