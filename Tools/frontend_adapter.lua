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
function Widget:IsVisible()return self.props.visible~=false end
function Widget:SetDisabled(value)self.props.disabled=not not value end
function Widget:GetAbsoluteLayout()
 local r=layouts[self.uid];return r and{x=r.ax or r.x,y=r.ay or r.y,w=r.w,h=r.h}or{x=0,y=0,w=0,h=0}
end
function Widget:Destroy()
 if self.parent then
  for i,child in ipairs(self.parent.children)do if child==self then table.remove(self.parent.children,i);break end end
 end
 self.parent=nil;self:ClearChildren();nodes[self.uid]=nil;layouts[self.uid]=nil
end
function Widget:Render()end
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
local measurements,requests={},{}
function UI.Theme.FontSize(value)return value*96/72 end
function UI.MeasureTextWidth(text,size)
 local key=size..':'..text
 if not measurements[key]then requests[key]={key=key,text=text,size=size}end
 return measurements[key]or 0
end
A.UI=UI;A.Widget=Widget
function A.Emit(kind,value)actions[#actions+1]={kind=kind,value=value}end
function A.Measure(values)for _,row in ipairs(values)do measurements[row.key]=row.width end;requests={}end
function UI.SetRoot(value)root=value end
function UI.Shutdown()root=nil;nodes={}end
package.preload['urhox-libs/UI']=function()return UI end
package.loaded['urhox-libs/UI']=UI
local storage,invalidStorage={},{}
local transaction,writeRequest
local function resumeTransaction(...)
 local ok,value=coroutine.resume(transaction,...)
 if not ok then transaction=nil;writeRequest=nil;error(value)end
 if coroutine.status(transaction)=='dead'then transaction=nil;writeRequest=nil
 else writeRequest=assert(value,'Storage transaction yielded without a request')end
end
function A.Run(fn)assert(not transaction,'UI transaction still pending');transaction=coroutine.create(fn);resumeTransaction()end
function A.ResumeStorage(ok,message)assert(transaction and writeRequest);writeRequest=nil;resumeTransaction(ok,message)end
local Store={}
function Store.Read(name)
 local value=storage[name];if value then return value,1,2 end
 return nil,0,1,invalidStorage[name]and'invalid'or'missing'
end
function Store.Write(name,value)
 if invalidStorage[name]then return false,'存档损坏，原文件已保留。'end
 if transaction then
  local ok,message=coroutine.yield({name=name,value=value})
  if not ok then return false,message end
  storage[name]=value;invalidStorage[name]=nil;return true
 end
 storage[name]=value;writes[name]=value;return true
end
package.loaded['game.Storage']=Store
package.preload['game.Storage']=function()return Store end
function A.SeedStorage(name,value)storage[name]=value;invalidStorage[name]=nil end
function A.SeedInvalidStorage(name)storage[name]=nil;invalidStorage[name]=true end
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
 return{uid=node.uid,kind=node.kind,props=clean(node.props),children=children,events={onClick=type(node.props.onClick)=='function',onChange=type(node.props.onChange)=='function'},scrollRevision=node.scrollRevision or 0}
end
local binaryEncoder
function A.Binary(encoder)assert(type(encoder)=='function');binaryEncoder=encoder end
function A.Snapshot(binary)
 local result={writeRequest=writeRequest,root=root and describe(root),actions=actions,writes=writes,scale=A.scale and A.scale()or 1,measurements=requests,extra=A.Extra and A.Extra()or{}}
 if not writeRequest then actions={};writes={}end
 -- Native storage requests may legitimately exceed presentation wire limits.
 -- Keep their original Codec transport and generation/resume behavior intact.
 if binary and not writeRequest then assert(binaryEncoder,'UI binary encoder not configured');return binaryEncoder(result)end
 return require('platform.Codec').Encode(result,1)
end
function A.Size(w,h,pixelRatio)width,height,dpr=w,h,pixelRatio;graphics.width=w;graphics.height=h end
function A.Start(w,h,pixelRatio)
 width,height,dpr=w,h,pixelRatio;graphics.width=w;graphics.height=h
 local function action(kind,value)actions[#actions+1]={kind=kind,value=value}end
 require('game.Frontend').Start{
  onNewGame=function(value)action('newGame',value)end,
  onContinue=function(value)action('continue',value)end,
  onPeace300Review=function()action('peace300')end,
  onLegacyContinue=function()action('legacyContinue')end}
end
-- Original NativeSave chooses and validates both generations. Files are read-only.
function A.ReadLegacy(first,second)
 local previous=File
 File=function(path)
  local bytes=path=='original-sim-3d-normal-v1-1.json'and first or path=='original-sim-3d-normal-v1-2.json'and second or nil
  return{IsOpen=function()return bytes~=nil end,ReadString=function()return bytes end,Close=function()end}
 end
 local reader=require('scheme1.NativeSave')
 local latest
 for i=1,20 do local name,value=debug.getupvalue(reader.Read,i);if name=='latest'then latest=value;break end end
 assert(latest,'Frozen NativeSave.Read latest contract changed')
 -- Export before Attach: TownSession.LoadSnapshot performs the original single Attach.
 -- Attaching here and again during load increments navigationRevision twice.
 local ok,data,_,why=pcall(latest)
 local message
 if ok and not data then local ignored;ignored,message,why=reader.Read()end
 File=previous
 if not ok then error(data)end
 if not data then return{message=message,reason=why}end
 return{payload=require('platform.Codec').Encode({version=1,domain='original-sim-3d-normal-v1',world=require('sim.Game').Snapshot(data.world),actors=data.actors,cargo=data.cargo},1)}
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
 for _,row in ipairs(values)do layouts[row.uid]={x=row.x,y=row.y,ax=row.ax,ay=row.ay,w=row.w,h=row.h}end
 if A.TownLayout then A.TownLayout()else require('game.Frontend').Fit()end
end
function A.Back()local state=GameMenuTest.State();if state.page~='home'then GameMenuTest.Page('home')end end
return A
