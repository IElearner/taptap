// SPDX-License-Identifier: AGPL-3.0-only
using System;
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
        private bool World(Vector2 point)=>OverInterface==null||!OverInterface(point);
        private void Update()
        {
            if(!Session||!Session.Ready||Session.Failure!=null||!Rig)return;
            var point=(Vector2)Input.mousePosition;
            if(World(point))
            {
                float wheel=Input.mouseScrollDelta.y;if(wheel!=0)Rig.Zoom(wheel>0?.87f:1.15f);
                if(Input.GetMouseButtonDown(0)||Input.GetMouseButtonDown(1)){button=Input.GetMouseButtonDown(0)?0:1;previous=start=point;distance=0;}
            }
            if(button>=0)
            {
                var delta=point-previous;distance+=Mathf.Abs(delta.x)+Mathf.Abs(delta.y);
                if(delta.sqrMagnitude>0){if(button==0)Rig.Pan(previous,point,Session.Authority.Ground);else Rig.Rotate(delta,InputScale);previous=point;}
                if(Input.GetMouseButtonUp(button)){if(button==0&&distance<8&&World(point))Selected?.Invoke(start);button=-1;}
            }
            // UI overlays own keyboard focus and shortcuts while open.
            if(!World(point))return;
            if(Input.GetKeyDown(KeyCode.Q))Rig.Step(-1);if(Input.GetKeyDown(KeyCode.E))Rig.Step(1);
            if(Input.GetKeyDown(KeyCode.Space))Session.SetPaused(!Session.Paused);
            if(Input.GetKeyDown(KeyCode.F5))Session.Save("quick");
        }
        private void OnDisable(){button=-1;}
    }
}
