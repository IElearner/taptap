// SPDX-License-Identifier: AGPL-3.0-only
using System;
using MerchantKnights.Core;
using UnityEngine;
using UnityEngine.UIElements;

namespace MerchantKnights.Runtime
{
    public sealed class OriginalTownInterface:MonoBehaviour
    {
        public TownSession Session;
        public float PixelRatio=1;
        public event Action<LuaTable> ActionRequested;
        public string Failure{get;private set;}
        public LuaTable Extra=>state==null?new LuaTable():state.Table("extra");
        public TownInteraction Interaction{get;private set;}
        private TownMinimapView minimap;
        private UIDocument document;private PanelSettings panel;private OriginalWidgetTree tree;
        private Rect safeArea;private int width,height;private long lastTick=-1;private bool dirty,ownsPanel;private LuaTable state;
        public void Initialize()
        {
            PixelRatio=TownDisplayMetrics.PixelRatio(PixelRatio);
            document=GetComponent<UIDocument>()??gameObject.AddComponent<UIDocument>();panel=document.panelSettings;
            if(!panel){panel=ScriptableObject.CreateInstance<PanelSettings>();panel.scaleMode=PanelScaleMode.ConstantPixelSize;document.panelSettings=panel;ownsPanel=true;}
            tree=new OriginalWidgetTree(document.rootVisualElement,new OriginalUiAssets(),Dispatch);width=Mathf.Max(1,Screen.width);height=Mathf.Max(1,Screen.height);
            minimap=new TownMinimapView(Session.Widgets);
            var input=Session.GetComponent<TownInput>()??Session.gameObject.AddComponent<TownInput>();input.Session=Session;input.Rig=Session.CameraRig;input.OverInterface=Blocks;input.InputScale=PixelRatio;
            Interaction=GetComponent<TownInteraction>()??gameObject.AddComponent<TownInteraction>();Interaction.Session=Session;Interaction.Interface=this;Interaction.Initialize();
            Apply(Session.Widgets.StartTown(width,height,PixelRatio));Refresh();lastTick=Session.Tick;
        }
        private long TimerStart()=>Session.PerformanceSample==null?0:System.Diagnostics.Stopwatch.GetTimestamp();
        private void Timed(ref long start,string name){if(Session.PerformanceSample==null)return;long now=System.Diagnostics.Stopwatch.GetTimestamp();Session.PerformanceSample(name,(now-start)*1000d/System.Diagnostics.Stopwatch.Frequency);start=now;}
        private void Dispatch(long uid,string kind,object value){try{Apply(Session.Widgets.Event(uid,kind,value));Refresh();}catch(Exception error){Fail(error);}}
        private void Apply(LuaTable value)
        {
            state=value;panel.scale=TownValues.Number(value.Get("scale"));tree.SetDisplayMetrics(panel.scale,panel.targetTexture?new Rect(0,0,width,height):Screen.safeArea,width,height);tree.Render(value.Table("root"));dirty=true;
            var extra=value.Table("extra");bool paused=extra.Get("paused")is bool p&&p;if(Session.Paused!=paused)Session.SetPaused(paused);
            int speed=(int)extra.Integer("displaySpeed");if(Session.DisplaySpeed!=speed)Session.SetSpeed(speed);
            if(Session.CameraRig){Session.CameraRig.SideInset=TownValues.Number(extra.Get("side"))*Mathf.Max(.5f,PixelRatio);Session.CameraRig.Apply();}
            foreach(LuaTable action in value.Table("actions").Values)Handle(action);
            if(Interaction)Interaction.Draw();minimap?.Refresh(document.rootVisualElement);
        }
        private void Handle(LuaTable action)
        {
            string kind=action.Get("kind")as string;var rig=Session.CameraRig;
            if(kind=="cameraStep"&&rig)rig.Step((int)(long)action.Get("value"));
            else if(kind=="zoom"&&rig)rig.Zoom(TownValues.Number(action.Get("value")));
            else if(kind=="cameraRefresh"&&rig)rig.Apply();
            else if(kind=="restoreCamera"&&rig&&action.Get("value")is LuaTable old)rig.Restore(old);
            else if(kind=="building"&&rig)
            {
                var rows=Session.PoseFrame.Table("buildings");if(rows.TryGetValue(action.Get("value"),out var selected)&&selected is LuaTable row){rig.FocusBuilding(row);rig.Span=16;rig.Apply();}
            }
            else if(kind=="overview"&&rig)rig.Overview(Session.PoseFrame.Table("buildings"));
            else if(kind=="mapFocus"&&rig){var at=action.Table("value");float cell=TownValues.Number(Extra.Get("cell"));float x=TownValues.Number(at.Get("x"))*cell,z=TownValues.Number(at.Get("y"))*cell;rig.Focus=new Vector3(x,.7f+(float)Session.Authority.Ground(x,z),z);rig.Apply();}
            else if(kind=="unit"&&rig&&Session.PoseFrame.Table("units").TryGetValue(action.Get("value"),out var unit)&&unit is LuaTable person){rig.Focus=TownValues.Vector(person.Table("position"))+Vector3.up*.85f;rig.Span=5.5f;rig.Apply();}
            else ActionRequested?.Invoke(action);
        }
        public void ApplyPointer(string kind,double x,double y,string hitKind,long id)=>Apply(Session.Widgets.TownPointer(kind,x,y,hitKind,id));
        public void Invoke(string kind,object value=null)=>Apply(Session.Widgets.TownAction(kind,value));
        private LuaTable CameraState()
        {
            var values=Session.CameraRig?Session.CameraRig.Snapshot():new LuaTable();values["inputClock"]=Time.realtimeSinceStartupAsDouble;return values;
        }
        public void Refresh(){long timer=TimerStart();var value=Session.Widgets.RefreshTown(CameraState());Timed(ref timer,"ui-refresh-bridge");Apply(value);Timed(ref timer,"ui-refresh-apply");}
        public bool Blocks(Vector2 physical)=>tree.TextInputFocused||Session.Widgets.TownBlocks(physical.x,Screen.height-physical.y);
        public void UpdateThoughts()
        {
            if(!Session.Ready||!Session.CameraRig||Failure!=null)return;
            long timer=TimerStart();var poses=new LuaTable();var points=new LuaTable();var camera=Session.CameraRig.Camera;
            foreach(var entry in Session.PoseFrame.Table("units"))
            {
                var row=(LuaTable)entry.Value;var at=row.Table("position");var head=new Vector3(TownValues.Number(at[1L]),TownValues.Number(Convert.ToDouble(at[2L],System.Globalization.CultureInfo.InvariantCulture)+1.85),TownValues.Number(at[3L]));var screen=camera.WorldToViewportPoint(head);
                poses[entry.Key]=new LuaTable{{"position",row.Table("position")},{"mode",row.Get("mode")},{"visible",row.Get("visible")??true}};
                points[entry.Key]=new LuaTable{{"x",(double)screen.x},{"y",(double)(1-screen.y)}};
            }
            Timed(ref timer,"ui-thoughts-input");var value=Session.Widgets.TownThoughts(poses,points,CameraState());Timed(ref timer,"ui-thoughts-bridge");Apply(value);Timed(ref timer,"ui-thoughts-apply");
        }
        public void LoadedCamera(LuaTable saved=null){Refresh();Apply(Session.Widgets.TownLoadedCamera(saved));}
        public void LoadFailure(string message,bool initial=false)=>Apply(Session.Widgets.TownLoadFailure(message,initial));
        public void QuickSave(){try{Apply(Session.Widgets.SaveTown("quick"));}catch(Exception error){Fail(error);}}
        private void Update()
        {
            if(!Session||!Session.Ready||Failure!=null)return;
            try
            {
                int displayWidth=panel.targetTexture?panel.targetTexture.width:Screen.width,displayHeight=panel.targetTexture?panel.targetTexture.height:Screen.height;var displaySafeArea=panel.targetTexture?new Rect(0,0,displayWidth,displayHeight):Screen.safeArea;
                if(width!=displayWidth||height!=displayHeight||safeArea!=displaySafeArea||PixelRatio!=TownDisplayMetrics.PixelRatio(PixelRatio)){width=displayWidth;height=displayHeight;safeArea=displaySafeArea;PixelRatio=TownDisplayMetrics.PixelRatio(PixelRatio);Apply(Session.Widgets.ResizeTown(width,height,PixelRatio));}
                if(lastTick!=Session.Tick){Refresh();lastTick=Session.Tick;}
                if(Input.GetKeyDown(KeyCode.Escape))Apply(Session.Widgets.BackTown());
                if(!(state.Table("extra").Get("modal")is string)&&!tree.TextInputFocused)
                {
                    if(Input.GetKeyDown(KeyCode.Q))Invoke("cameraStep",-1L);if(Input.GetKeyDown(KeyCode.E))Invoke("cameraStep",1L);
                    if(Input.GetKeyDown(KeyCode.Space))Invoke("pause");if(Input.GetKeyDown(KeyCode.F5))QuickSave();
                    if(Input.GetKeyDown(KeyCode.B))OpenPage("build");if(Input.GetKeyDown(KeyCode.U))OpenPage("recruit");if(Input.GetKeyDown(KeyCode.M))OpenPage("army");if(Input.GetKeyDown(KeyCode.O))OpenPage("goals");if(Input.GetKeyDown(KeyCode.I))OpenPage("stock");
                }
                if(dirty)
                {
                    dirty=false;if(state.Table("measurements").Count>0){Session.Widgets.Measure(tree.Measure(state.Table("measurements")));Refresh();}
                    var before=state.Table("root");var next=Session.Widgets.Layout(tree.Layout());if(!ExactSaveCodec.Exact(before,next.Table("root")))Apply(next);
                }
            }
            catch(Exception error){Fail(error);}
        }
        public void SetViewport(int w,int h,RenderTexture target)
        {
            width=w;height=h;panel.targetTexture=target;panel.clearColor=false;Apply(Session.Widgets.ResizeTown(w,h,PixelRatio));
        }
        public void OpenPage(string page)=>Apply(Session.Widgets.TownPage(page));
        public void FitLayout()
        {
            if(state.Table("measurements").Count>0){Session.Widgets.Measure(tree.Measure(state.Table("measurements")));Refresh();}
            Apply(Session.Widgets.Layout(tree.Layout()));
        }
        public void Hide(){enabled=false;if(document)document.rootVisualElement.style.display=DisplayStyle.None;}
        private void Fail(Exception error){Failure=error.ToString();Session.SetPaused(true);Debug.LogException(error);enabled=false;}
        private void OnDestroy(){if(ownsPanel&&panel)Destroy(panel);}
    }
}
