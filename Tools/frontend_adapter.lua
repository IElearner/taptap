-- SPDX-License-Identifier: AGPL-3.0-only
-- Widget command host for the unchanged game.Frontend/Style. Unity supplies layout and events.
local A={};local root,nodes,nextId,actions,writes,layouts=nil,{},0,{},{},{}
local width,height,dpr=1280,960,1
local Widget={};Widget.__index=Widget
function Widget:AddChild(child)
 assert(getmetatable(child)==Widget,'Expected a recorded widget')
 self.children[#self.children+1]=child;child.parent=self;return child
end
function Widget:ClearChildren()for _,child in ipairs(self.children)do child.parent=nil end;self.children={}end
function Widget:SetStyle(values)for k,v in pairs(values)do self.props[k]=v end end
function Widget:SetText(value)self.props.text=value end
function Widget:SetFontSize(value)self.props.fontSize=value end
function Widget:SetVisible(value)self.props.visible=not not value end
function Widget:GetLayout()return layouts[self.uid]or{w=0,h=0,x=0,y=0}end
function Widget:ScrollToTop()self.scrollRevision=(self.scrollRevision or 0)+1 end
local function create(kind,props)
 nextId=nextId+1;local widget=setmetatable({kind=kind,uid=nextId,props={},children={}},Widget);nodes[nextId]=widget
 for k,v in pairs(props or{})do if k~='children'then widget.props[k]=v end end
 for _,child in ipairs((props or{}).children or{})do widget:AddChild(child)end
 return widget
end
local UI={Scale={},Theme={defaultTheme={}}}
for _,kind in ipairs({'Panel','SafeAreaView','Label','Button','TextField','ScrollView'})do UI[kind]=function(p)return create(kind,p)end end
function UI.Scale.DPR()return dpr end
function UI.Scale.DEFAULT()return dpr*math.max(.625,math.min(1,math.sqrt(math.min(width,height)/dpr/720)))end
function UI.Theme.ExtendTheme(_,value)return value end
function UI.Init(options)A.scale=options.scale end
function UI.SetRoot(value)root=value end
function UI.Shutdown()root=nil;nodes={}end
package.preload['urhox-libs/UI']=function()return UI end
package.loaded['urhox-libs/UI']=UI
local storage={}
local Store={}
function Store.Read(name)
 local value=storage[name];if value then return value,1,2 end
 return nil,0,1,'missing'
end
function Store.Write(name,value)
 -- The C# caller flushes this exact value through GenerationSaveStore before accepting the UI update.
 storage[name]=value;writes[name]=value;return true
end
package.loaded['game.Storage']=Store
package.preload['game.Storage']=function()return Store end
function A.SeedStorage(name,value)storage[name]=value end
_G.graphics={GetWidth=function()return width end,GetHeight=function()return height end,GetDPR=function()return dpr end}
_G.input={}
_G.Node=function()
 local receiver={}
 function receiver:SubscribeToEvent()end -- lifecycle events are delivered explicitly by this host
 function receiver:UnsubscribeFromAllEvents()end
 return{CreateScriptObject=function()return receiver end,Dispose=function()end}
end
local function clean(value)
 local kind=type(value)
 if kind=='function'or kind=='nil'then return nil end
 if kind=='table'then
  local result={};for key,entry in pairs(value)do if type(entry)~='function'then result[key]=clean(entry)end end;return result
 end
 assert(kind=='string'or kind=='boolean'or kind=='number','Unsupported UI property '..kind);return value
end
local function describe(node)
 local children={};for i,child in ipairs(node.children)do children[i]=describe(child)end
 return{uid=node.uid,kind=node.kind,props=clean(node.props),children=children,scrollRevision=node.scrollRevision or 0}
end
function A.Snapshot()
 local result={root=root and describe(root),actions=actions,writes=writes,scale=A.scale and A.scale()or 1}
 actions={};writes={};return require('platform.Codec').Encode(result,1)
end
function A.Start(w,h,pixelRatio)
 width,height,dpr=w,h,pixelRatio;graphics.width=w;graphics.height=h
 local function action(kind,value)actions[#actions+1]={kind=kind,value=value}end
 require('game.Frontend').Start{
  onNewGame=function(value)action('newGame',value)end,
  onContinue=function(value)action('continue',value)end,
  onPeace300Review=function()action('peace300')end}
end
function A.Event(uid,event,value)
 local widget=assert(nodes[uid],'Unknown widget');if widget.props.disabled or widget.props.visible==false then return end
 -- Reject detached stale callbacks after a page rebuild.
 local current=widget;while current and current~=root do current=current.parent end;if not current then return end
 if event=='onChange'then widget.props.value=value end
 local fn=widget.props[event];assert(type(fn)=='function','Widget has no handler for '..event)
 fn(widget,value)
end
function A.Resize(w,h,pixelRatio)
 width,height,dpr=w,h,pixelRatio;graphics.width=w;graphics.height=h;require('game.Frontend').Resize()
end
function A.Layout(values)
 for _,row in ipairs(values)do layouts[row.uid]={x=row.x,y=row.y,w=row.w,h=row.h}end
 require('game.Frontend').Fit()
end
function A.Back()local state=GameMenuTest.State();if state.page~='home'then GameMenuTest.Page('home')end end
return A
