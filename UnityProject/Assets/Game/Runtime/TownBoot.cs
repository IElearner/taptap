// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections;
using MerchantKnights.Core;
using UnityEngine;

namespace MerchantKnights.Runtime
{
    // Menu and live town share production storage. The full original in-town interface is a separate migration stage.
    public sealed class TownBoot:MonoBehaviour
    {
        private OriginalFrontendView menu;private TownSession session;private TownInput input;
        private bool showingMenu=true,busy;
        public string Failure{get;private set;}
        private void Start()
        {
            if(System.Linq.Enumerable.Any(Environment.GetCommandLineArgs(),x=>x.StartsWith("--town-check=",StringComparison.Ordinal))){UnityEngine.SceneManagement.SceneManager.LoadScene("Town");return;}
            menu=new GameObject("OriginalFrontend").AddComponent<OriginalFrontendView>();menu.transform.SetParent(transform,false);menu.ActionRequested+=Action;
        }
        private void Action(LuaTable action)
        {
            if(busy)return;string kind=(string)action.Get("kind");
            if(kind=="newGame")StartCoroutine(Open(action.Table("value"),null,false));
            else if(kind=="continue")StartCoroutine(Open(null,action.Get("value")as string,false));
            else if(kind=="peace300")StartCoroutine(Open(null,null,true));
        }
        private IEnumerator Open(LuaTable options,string slot,bool review)
        {
            busy=true;Failure=null;
            if(session)Destroy(session.gameObject);
            var camera=Camera.main;
            if(!camera){camera=new GameObject("TownCamera").AddComponent<Camera>();camera.tag="MainCamera";camera.clearFlags=CameraClearFlags.SolidColor;camera.backgroundColor=new Color(.36f,.40f,.30f);}
            var rig=camera.GetComponent<TownCameraRig>()??camera.gameObject.AddComponent<TownCameraRig>();rig.Camera=camera;
            var root=new GameObject("TownSession");root.transform.SetParent(transform,false);session=root.AddComponent<TownSession>();session.AutoStart=false;session.CameraRig=rig;session.BundledReview=review;
            if(options!=null){session.Mode=(string)options.Get("mode");session.Difficulty=(string)options.Get("difficulty");session.Seed=options.Integer("seed");}
            input=root.AddComponent<TownInput>();input.Session=session;input.Rig=rig;input.enabled=false;
            var operations=new StackEnumerator(session.Initialize());
            while(operations.MoveNext())yield return operations.Current;
            if(operations.Error==null&&options==null&&!review)
            {
                operations=new StackEnumerator(session.Load(slot));while(operations.MoveNext())yield return operations.Current;
            }
            if(operations.Error!=null){Failure=operations.Error.ToString();Debug.LogException(operations.Error);session.SetPaused(true);}
            else{menu.Hide();showingMenu=false;input.enabled=true;}
            busy=false;
        }
        private void Update()
        {
            if(!showingMenu&&!busy&&session&&Input.GetKeyDown(KeyCode.Escape))
            {
                session.SetPaused(true);input.enabled=false;showingMenu=true;menu.Restart();
            }
        }
        private sealed class StackEnumerator:IEnumerator
        {
            private readonly System.Collections.Generic.Stack<IEnumerator> stack=new System.Collections.Generic.Stack<IEnumerator>();
            public Exception Error;public object Current{get;private set;}
            public StackEnumerator(IEnumerator operation){stack.Push(operation);}
            public bool MoveNext()
            {
                while(stack.Count>0)
                {
                    bool moved;try{moved=stack.Peek().MoveNext();}catch(Exception error){Error=error;return false;}
                    if(!moved){stack.Pop();continue;}Current=stack.Peek().Current;if(Current is IEnumerator nested){stack.Push(nested);continue;}return true;
                }
                return false;
            }
            public void Reset()=>throw new NotSupportedException();
        }
    }
}
