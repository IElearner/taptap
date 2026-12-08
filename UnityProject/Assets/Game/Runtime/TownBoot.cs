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
        private bool showingMenu=true,busy;private LuaTable pending;
        public string Failure{get;private set;}
        private void Start()
        {
            if(System.Linq.Enumerable.Any(Environment.GetCommandLineArgs(),x=>x.StartsWith("--town-check=",StringComparison.Ordinal)||x.StartsWith("--town-visual-check=",StringComparison.Ordinal)||x.StartsWith("--town-acceptance-check=",StringComparison.Ordinal))){UnityEngine.SceneManagement.SceneManager.LoadScene("Town");return;}
            menu=new GameObject("OriginalFrontend").AddComponent<OriginalFrontendView>();menu.transform.SetParent(transform,false);menu.ActionRequested+=Action;
        }
        private void Action(LuaTable action)
        {
            if(!busy)pending=action;
        }
        private void DispatchAction(LuaTable action)
        {
            string kind=(string)action.Get("kind");
            if(kind=="newGame"||kind=="restartCampaign")StartCoroutine(Open(action.Table("value"),null,false));
            else if(kind=="continue")StartCoroutine(Open(null,action.Get("value")as string,false));
            else if(kind=="legacyContinue")StartCoroutine(Open(null,null,false,true));
            else if(kind=="peace300")StartCoroutine(Open(null,null,true));
            else if(kind=="loadSlot")StartCoroutine(Load(action.Get("value")as string));
            else if(kind=="returnToMenu")
            {
                if(session){session.SetPaused(true);if(input)input.enabled=false;if(session.InterfaceView)session.InterfaceView.Hide();Destroy(session.gameObject);session=null;input=null;}
                showingMenu=true;menu.Restart();
            }
        }
        private static string LoadMessage(Exception error)
        {
            if(error.Message.Contains("原版经营3D进度"))return error.Message;
            if(error is FormatException)return "存档版本不兼容。";
            if(error.Message.Contains("No save"))return "尚无存档。";
            return "此存档无法读取，原文件已保留。";
        }
        private IEnumerator Load(string slot)
        {
            busy=true;
            try
            {
                using var operations=new StackEnumerator(session.Load(slot));
                while(operations.MoveNext())yield return operations.Current;
                if(operations.Error!=null)session.InterfaceView.LoadFailure(LoadMessage(operations.Error));
            }
            finally{busy=false;}
        }
        private IEnumerator Open(LuaTable options,string slot,bool review,bool legacy=false)
        {
            busy=true;Failure=null;
            if(session)Destroy(session.gameObject);
            var camera=Camera.main;
            if(!camera){camera=new GameObject("TownCamera").AddComponent<Camera>();camera.tag="MainCamera";camera.clearFlags=CameraClearFlags.SolidColor;camera.backgroundColor=new Color(.36f,.40f,.30f);}
            var rig=camera.GetComponent<TownCameraRig>()??camera.gameObject.AddComponent<TownCameraRig>();rig.Camera=camera;rig.Yaw=30;rig.Pitch=32;
            var root=new GameObject("TownSession");root.transform.SetParent(transform,false);session=root.AddComponent<TownSession>();session.AutoStart=false;session.CameraRig=rig;session.BundledReview=review;session.EnableOriginalInterface=true;session.InterfaceAction+=GameAction;
            if(options!=null){session.Mode=(string)options.Get("mode");session.Difficulty=(string)options.Get("difficulty");session.Seed=options.Integer("seed");}
            input=root.AddComponent<TownInput>();input.Session=session;input.Rig=rig;input.enabled=false;input.OverInterface=point=>session.InterfaceView&&session.InterfaceView.Blocks(point);
            var operations=new StackEnumerator(session.Initialize());
            while(operations.MoveNext())yield return operations.Current;
            if(operations.Error==null&&options==null&&!review)
            {
                if(legacy)
                {
                    var saved=menu.ReadLegacy();
                    if(saved.Get("payload")is string payload){operations=new StackEnumerator(session.LoadSnapshot(payload));while(operations.MoveNext())yield return operations.Current;}
                    else operations.Error=new InvalidOperationException(saved.Get("message")as string??"原版经营3D进度未通过校验");
                }
                else{operations=new StackEnumerator(session.Load(slot));while(operations.MoveNext())yield return operations.Current;}
            }
            if(operations.Error!=null)
            {
                Failure=operations.Error.ToString();
                if(session.InterfaceView){menu.Hide();showingMenu=false;input.enabled=true;session.InterfaceView.LoadFailure(LoadMessage(operations.Error),true);}
                else{Debug.LogException(operations.Error);session.SetPaused(true);}
            }
            else{menu.Hide();showingMenu=false;input.enabled=true;}
            busy=false;
        }
        private void GameAction(LuaTable action)
        {
            if(!busy)pending=action;
        }
        private void Update()
        {
            if(!busy&&pending!=null){var next=pending;pending=null;DispatchAction(next);}
            if(!showingMenu&&!busy&&session&&!session.InterfaceView&&Input.GetKeyDown(KeyCode.Escape))
            {
                session.SetPaused(true);input.enabled=false;showingMenu=true;menu.Restart();
            }
        }
        private sealed class StackEnumerator:IEnumerator,IDisposable
        {
            private readonly System.Collections.Generic.Stack<IEnumerator> stack=new System.Collections.Generic.Stack<IEnumerator>();
            public Exception Error;public object Current{get;private set;}
            public StackEnumerator(IEnumerator operation){stack.Push(operation);}
            public bool MoveNext()
            {
                while(stack.Count>0)
                {
                    bool moved;try{moved=stack.Peek().MoveNext();}catch(Exception error){Error=error;Dispose();return false;}
                    if(!moved){(stack.Pop() as IDisposable)?.Dispose();continue;}Current=stack.Peek().Current;if(Current is IEnumerator nested){stack.Push(nested);continue;}return true;
                }
                return false;
            }
            public void Reset()=>throw new NotSupportedException();
            public void Dispose(){while(stack.Count>0)(stack.Pop() as IDisposable)?.Dispose();}
        }
    }
}
