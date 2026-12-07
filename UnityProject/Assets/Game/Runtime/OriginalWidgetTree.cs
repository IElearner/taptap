// SPDX-License-Identifier: AGPL-3.0-only
using System;
using System.Collections.Generic;
using System.Linq;
using MerchantKnights.Core;
using UnityEngine;
using UnityEngine.UIElements;

namespace MerchantKnights.Runtime
{
    // The frozen Lua owns tree structure, text, actions, dimensions, colors and image slices.
    // Unity provides Yoga layout, text rasterization, scrolling and pointer dispatch.
    public sealed class OriginalWidgetTree
    {
        private float pixelScale=1;private Rect safeArea;private int physicalWidth,physicalHeight;
        public void SetDisplayMetrics(float scale,Rect safe,int width,int height){pixelScale=scale;safeArea=safe;physicalWidth=width;physicalHeight=height;}
        public bool TextInputFocused
        {
            get
            {
                var element=root.panel?.focusController?.focusedElement as VisualElement;
                while(element!=null){if(element is TextField)return true;element=element.parent;}
                return false;
            }
        }
        private readonly VisualElement root;
        private readonly OriginalUiAssets assets;
        private readonly Action<long,string,object> dispatch;
        private readonly Dictionary<long,VisualElement> widgets=new Dictionary<long,VisualElement>();
        private readonly Dictionary<long,long> scrollRevisions=new Dictionary<long,long>();
        private readonly Dictionary<long,LuaTable> properties=new Dictionary<long,LuaTable>();
        public OriginalWidgetTree(VisualElement root,OriginalUiAssets assets,Action<long,string,object> dispatch){this.root=root;this.assets=assets;this.dispatch=dispatch;}
        public void Render(LuaTable tree)
        {
            var seen=new HashSet<long>();var top=Reconcile(tree,seen);
            if(root.childCount!=1||root[0]!=top){root.Clear();root.Add(top);}
            foreach(long uid in widgets.Keys.Where(x=>!seen.Contains(x)).ToArray()){widgets[uid].RemoveFromHierarchy();widgets.Remove(uid);properties.Remove(uid);scrollRevisions.Remove(uid);}
        }
        private VisualElement Reconcile(LuaTable node,HashSet<long> seen)
        {
            long uid=node.Integer("uid");seen.Add(uid);string kind=(string)node.Get("kind");var p=node.Table("props");properties[uid]=p;
            if(!widgets.TryGetValue(uid,out var element))
            {
                if(kind=="Button")element=new Button(()=>dispatch(uid,"onClick",null));
                else if(kind=="Label")element=new Label();
                else if(kind=="TextField")
                {
                    var input=new TextField();input.isDelayed=false;input.RegisterValueChangedCallback(e=>dispatch(uid,"onChange",e.newValue));element=input;
                }
                else if(kind=="ScrollView")element=new ScrollView(ScrollViewMode.Vertical);
                else element=new VisualElement();
                widgets.Add(uid,element);
                if(kind!="Button"&&kind!="TextField"&&node.Table("events").Get("onClick")is bool click&&click)
                    element.RegisterCallback<ClickEvent>(e=>{dispatch(uid,"onClick",new LuaTable{{"x",(double)e.position.x},{"y",(double)e.position.y}});e.StopPropagation();});
                if(kind=="Button")
                {
                    element.RegisterCallback<PointerEnterEvent>(_=>Image(uid,"hoverBackgroundImage"));
                    element.RegisterCallback<PointerLeaveEvent>(_=>Image(uid,"backgroundImage"));
                    element.RegisterCallback<PointerDownEvent>(_=>Image(uid,"pressedBackgroundImage"));
                    element.RegisterCallback<PointerUpEvent>(_=>Image(uid,"hoverBackgroundImage"));
                }
            }
            Apply(element,p,kind);
            if(kind=="SafeAreaView"&&physicalWidth>0&&physicalHeight>0)
            {
                var safe=safeArea.width>0&&safeArea.height>0?safeArea:new Rect(0,0,physicalWidth,physicalHeight);
                element.style.position=Position.Absolute;element.style.left=safe.xMin/pixelScale;element.style.top=(physicalHeight-safe.yMax)/pixelScale;
                element.style.width=safe.width/pixelScale;element.style.height=safe.height/pixelScale;
            }
            if(kind=="TextField")return element;
            var target=element is ScrollView scroll?scroll.contentContainer:element;
            var children=node.Table("children").OrderBy(x=>(long)x.Key).Select(x=>Reconcile((LuaTable)x.Value,seen)).ToArray();
            for(int i=target.childCount-1;i>=0;i--)if(!children.Contains(target[i]))target.RemoveAt(i);
            for(int i=0;i<children.Length;i++)if(i>=target.childCount||target[i]!=children[i])target.Insert(i,children[i]);
            float gap=Number(p.Get("gap"));bool row=p.Get("flexDirection")as string=="row";
            for(int i=0;i<children.Length;i++)
            {
                var cp=node.Table("children")[(long)i+1]as LuaTable;var childProps=cp.Table("props");
                if(row)children[i].style.marginRight=Number(childProps.Get("marginRight")??childProps.Get("marginHorizontal")??childProps.Get("margin"))+(i+1<children.Length?gap:0);
                else children[i].style.marginBottom=Number(childProps.Get("marginBottom")??childProps.Get("marginVertical")??childProps.Get("margin"))+(i+1<children.Length?gap:0);
            }
            if(element is ScrollView sv)
            {
                sv.horizontalScrollerVisibility=ScrollerVisibility.Hidden;sv.verticalScrollerVisibility=p.Get("showScrollbar")is bool show&&!show?ScrollerVisibility.Hidden:ScrollerVisibility.Auto;
                long revision=node.Integer("scrollRevision");if(!scrollRevisions.TryGetValue(uid,out long old)||old!=revision){sv.scrollOffset=Vector2.zero;scrollRevisions[uid]=revision;}
            }
            return element;
        }
        private void Image(long uid,string key)
        {
            var p=properties[uid];if(p.Get("disabled")is bool disabled&&disabled)key="disabledBackgroundImage";
            var path=p.Get(key)as string??p.Get("backgroundImage")as string;widgets[uid].style.backgroundImage=path==null?StyleKeyword.None:new StyleBackground(assets.Texture(path));
        }
        private static float Number(object value,float fallback=0)=>value==null?fallback:TownValues.Number(value);
        private static Color ColorOf(object value,Color fallback)
        {
            if(!(value is LuaTable v))return fallback;
            float Get(long i,float d)=>v.TryGetValue(i,out var n)?Number(n)/255f:d;
            return new Color(Get(1,0),Get(2,0),Get(3,0),Get(4,1));
        }
        private static StyleLength Length(object value)
        {
            if(value==null||value is string s&&s=="auto")return StyleKeyword.Auto;
            if(value is string text&&text.EndsWith("%",StringComparison.Ordinal))return new Length(float.Parse(text.Substring(0,text.Length-1),System.Globalization.CultureInfo.InvariantCulture),LengthUnit.Percent);
            return new Length(Number(value));
        }
        private void Apply(VisualElement e,LuaTable p,string kind)
        {
            var s=e.style;e.name=p.Get("id")as string??"legacy-widget";
            e.pickingMode=p.Get("pointerEvents")as string=="none"||p.Get("pointerEvents")as string=="box-none"?PickingMode.Ignore:PickingMode.Position;
            bool visible=!(p.Get("visible")is bool v)||v,enabled=!(p.Get("disabled")is bool d)||!d;e.SetEnabled(enabled);s.display=visible?DisplayStyle.Flex:DisplayStyle.None;
            s.position=p.Get("position")as string=="absolute"?Position.Absolute:Position.Relative;
            s.flexDirection=p.Get("flexDirection")as string=="row"?FlexDirection.Row:FlexDirection.Column;
            s.flexGrow=Number(p.Get("flexGrow"));s.flexShrink=Number(p.Get("flexShrink"),1);s.flexBasis=Length(p.Get("flexBasis"));
            s.flexWrap=p.Get("flexWrap")as string=="wrap"?Wrap.Wrap:Wrap.NoWrap;
            s.width=Length(p.Get("width"));s.height=Length(p.Get("height"));s.minWidth=Length(p.Get("minWidth"));s.minHeight=Length(p.Get("minHeight"));s.maxWidth=Length(p.Get("maxWidth"));s.maxHeight=Length(p.Get("maxHeight"));
            s.left=Length(p.Get("left"));s.top=Length(p.Get("top"));s.right=Length(p.Get("right"));s.bottom=Length(p.Get("bottom"));
            s.alignItems=p.Get("alignItems")as string=="center"?Align.Center:p.Get("alignItems")as string=="flex-start"?Align.FlexStart:p.Get("alignItems")as string=="flex-end"?Align.FlexEnd:Align.Stretch;
            s.justifyContent=p.Get("justifyContent")as string=="space-between"?Justify.SpaceBetween:p.Get("justifyContent")as string=="center"?Justify.Center:p.Get("justifyContent")as string=="flex-end"?Justify.FlexEnd:Justify.FlexStart;
            s.paddingTop=Number(p.Get("paddingTop")??p.Get("paddingVertical")??p.Get("padding"));s.paddingRight=Number(p.Get("paddingRight")??p.Get("paddingHorizontal")??p.Get("padding"));s.paddingBottom=Number(p.Get("paddingBottom")??p.Get("paddingVertical")??p.Get("padding"));s.paddingLeft=Number(p.Get("paddingLeft")??p.Get("paddingHorizontal")??p.Get("padding"));
            s.marginTop=Number(p.Get("marginTop")??p.Get("marginVertical")??p.Get("margin"));s.marginRight=Number(p.Get("marginRight")??p.Get("marginHorizontal")??p.Get("margin"));s.marginBottom=Number(p.Get("marginBottom")??p.Get("marginVertical")??p.Get("margin"));s.marginLeft=Number(p.Get("marginLeft")??p.Get("marginHorizontal")??p.Get("margin"));
            float border=Number(p.Get("borderWidth"));s.borderTopWidth=border;s.borderRightWidth=border;s.borderBottomWidth=border;s.borderLeftWidth=border;
            float radius=Number(p.Get("borderRadius"));s.borderTopLeftRadius=radius;s.borderTopRightRadius=radius;s.borderBottomLeftRadius=radius;s.borderBottomRightRadius=radius;
            s.unityFont=assets.Font;s.fontSize=Number(p.Get("fontSize"),14)*(96f/72f);s.color=ColorOf(p.Get("fontColor")??p.Get("textColor"),new Color32(57,37,23,255));
            s.backgroundColor=ColorOf(p.Get("backgroundColor"),Color.clear);
            s.unityTextAlign=p.Get("textAlign")as string=="center"||kind=="Button"?TextAnchor.MiddleCenter:TextAnchor.UpperLeft;
            s.whiteSpace=p.Get("whiteSpace")as string=="normal"?WhiteSpace.Normal:WhiteSpace.NoWrap;
            s.unityBackgroundImageTintColor=ColorOf(p.Get("imageTint"),Color.white);
            string image=p.Get(!enabled&&p.Get("disabledBackgroundImage")!=null?"disabledBackgroundImage":"backgroundImage")as string;
            s.backgroundImage=image==null?StyleKeyword.None:new StyleBackground(assets.Texture(image));
            string fit=p.Get("backgroundFit")as string;
            s.unityBackgroundScaleMode=fit=="contain"?ScaleMode.ScaleToFit:fit=="cover"?ScaleMode.ScaleAndCrop:ScaleMode.StretchToFill;
            var slice=p.Get("backgroundSlice")as LuaTable;s.unitySliceTop=slice==null?0:(int)Number(slice[1L]);s.unitySliceRight=slice==null?0:(int)Number(slice[2L]);s.unitySliceBottom=slice==null?0:(int)Number(slice[3L]);s.unitySliceLeft=slice==null?0:(int)Number(slice[4L]);
            if(e is TextElement label)label.text=p.Get("text")as string??"";
            if(e is TextField field)
            {
                field.maxLength=(int)Number(p.Get("maxLength"),-1);field.SetValueWithoutNotify(p.Get("value")as string??field.value);
                var hint=field.Q<Label>("legacy-placeholder");
                if(hint==null){hint=new Label{name="legacy-placeholder",pickingMode=PickingMode.Ignore};hint.style.position=Position.Absolute;hint.style.left=4;hint.style.right=4;hint.style.top=0;hint.style.bottom=0;hint.style.unityTextAlign=TextAnchor.MiddleLeft;hint.style.color=(Color)new Color32(110,82,51,255);field.Add(hint);}
                hint.text=p.Get("placeholder")as string??"";hint.style.display=string.IsNullOrEmpty(field.value)?DisplayStyle.Flex:DisplayStyle.None;
            }
        }
        public LuaTable Measure(LuaTable requests)
        {
            var result=new LuaTable();long index=0;
            var label=new Label();label.style.unityFont=assets.Font;
            foreach(LuaTable request in requests.Values)
            {
                label.style.fontSize=Number(request.Get("size"));string text=(string)request.Get("text");
                var size=label.MeasureTextSize(text,0,VisualElement.MeasureMode.Undefined,0,VisualElement.MeasureMode.Undefined);
                if(!float.IsNaN(size.x)&&!float.IsInfinity(size.x))result[++index]=new LuaTable{{"key",request.Get("key")},{"width",(double)size.x}};
            }
            return result;
        }
        public LuaTable Layout()
        {
            var result=new LuaTable();long index=0;
            foreach(var entry in widgets)
            {
                var r=entry.Value.layout;var absolute=entry.Value.worldBound;if(float.IsNaN(r.width)||float.IsNaN(r.height))continue;
                result[++index]=new LuaTable{{"uid",entry.Key},{"x",(double)r.x},{"y",(double)r.y},{"ax",(double)absolute.x},{"ay",(double)absolute.y},{"w",(double)r.width},{"h",(double)r.height}};
            }
            return result;
        }
    }
}
