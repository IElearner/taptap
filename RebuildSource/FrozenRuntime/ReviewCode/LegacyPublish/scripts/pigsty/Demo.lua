-- Lifecycle based on templates/scaffold-2d.lua; native Widget HUD + NanoVG scene.
local UI=require('urhox-libs/UI')
local Theme=require('reborn.JrpgTheme')
local Sim=require('pigsty.Simulation')
local Render=require('pigsty.Renderer')
local P=require('art.Draw')
local D={}
---@type any
local world,view,node,receiver,options
local labels={}
local accumulator=0
local function text(key,value)if labels[key]then labels[key]:SetText(value)end end
local function refresh()
 text('status',Sim.Status(world))
 text('stock',string.format('粮食  %d / 5\n生猪  %d / 5\n生皮  %d / 5',Sim.Stock(world,'house','wtCorn'),Sim.Stock(world,'house','wtPig'),Sim.Stock(world,'house','wtSkin')))
 text('warehouse',string.format('仓库：粮 %d · 猪 %d · 皮 %d',Sim.Stock(world,'warehouse','wtCorn'),Sim.Stock(world,'warehouse','wtPig'),Sim.Stock(world,'warehouse','wtSkin')))
 text('growth',table.concat((function()local t={};for i,p in ipairs(world.pigs)do t[i]=i..'槽 '..p.age..'/4'..(i==3 and'\n'or'  ')end;return t end)()))
 text('progress',string.format('本轮生产  %d%%\n完成出栏  %d 次',math.floor(Sim.Progress(world)*100),world.batches))
 text('pause',world.paused and'继续运行'or'暂停')
 text('work',world.enabled and'本轮结束后停工'or'恢复开工')
 text('transport',world.transport and'暂停脚夫运输'or'恢复脚夫运输')
 local e={};for i=math.max(1,#world.events-3),#world.events do
  local p=world.events[i];e[#e+1]=string.format('%02d:%02d  %s',math.floor(p.tick/600),math.floor(p.tick/10)%60,p.text)
 end;text('events',table.concat(e,'\n'))
end
local function act(kind)
 if kind=='home'then if options.onExit then options.onExit()end;return
 elseif kind=='reset'then world=Sim.New();accumulator=0
 elseif kind=='inspectSit'or kind=='inspectRise'then
  world=Sim.New();accumulator=0
  assert(Sim.Seek(world,kind=='inspectSit'and'seatTurn'or'seatRise',4000))
  world.paused=true
 elseif kind=='debug'then view.debug=not view.debug
 else Sim.Action(world,kind)end
 refresh()
end
local function label(key,value,size,color)
 local widget=UI.Label{text=value,fontSize=size or 13,fontColor=color or Theme.light,flexShrink=0,width='100%',whiteSpace='normal'}
 labels[key]=widget;return widget
end
local function button(key,value,kind)
 local b=UI.Button{text=value,height=34,width='100%',fontSize=12,backgroundColor=Theme.surface,textColor=Theme.light,
  borderColor=Theme.edge,borderWidth=1,borderRadius=0,onClick=function()act(kind)end}
 labels[key]=b;return b
end
local function hud()
 labels={}
 UI.SetRoot(UI.Panel{width='100%',height='100%',pointerEvents='box-none',children={
  UI.Panel{position='absolute',left=16,top=14,padding=10,backgroundColor=Theme.ink,borderColor=Theme.gold,borderWidth=1,children={
   UI.Label{text='猪圈 · 完整交互检阅',fontSize=17,fontColor=Theme.light},
   UI.Label{text='正门取料 → 侧门喂养 → 成长出栏 → 檐下休息',fontSize=11,fontColor=Theme.muted}}},
  UI.ScrollView{position='absolute',right=14,top=14,width=276,height='96%',scrollX=false,showScrollbar=true,
   children={UI.Panel{width='100%',padding=14,gap=8,
   backgroundColor=Theme.ink,borderColor=Theme.gold,borderWidth=2,children={
    label('section','养猪场',19,Theme.gold),label('status','',14),
    UI.Panel{height=1,backgroundColor=Theme.edge},label('stock','',15),
    label('progress','',12,Theme.muted),label('growth','',10,Theme.muted),
    label('warehouse','',11),UI.Panel{height=1,backgroundColor=Theme.edge},
    button('pause','暂停','pause'),button('step','单步 · 0.1 秒','step'),
    button('inspectSit','定位坐下过程','inspectSit'),button('inspectRise','定位起身过程','inspectRise'),
    button('work','本轮结束后停工','work'),button('transport','暂停脚夫运输','transport'),
    button('grain','仓库补充 5 粮','grain'),button('reset','重新开始检阅','reset'),
    button('debug','显示 / 隐藏交互挂点','debug'),button('home','返回游戏菜单','home'),
    label('events','',10,Theme.muted),
    label('note','正常速度 · 独立测试状态\n粮食、成长和运输均实际结算',10,Theme.muted)
   }}}}
 }})
 refresh()
end
function D.Start(nextOptions)
 options=nextOptions or{};world=Sim.New();accumulator=0
 UI.Init({theme=Theme.Create(),scale=UI.Scale.DEFAULT})
 view={vg=nvgCreate(0),artImages={},debug=false}
 view.fontId=nvgCreateFont(view.vg,'pigsty-font','Fonts/Reborn/FusionPixel-12px-Prop-zh_hans.ttf')
 node=Node();receiver=node:CreateScriptObject('LuaScriptObject')
 receiver:SubscribeToEvent('Update',function(_,_,data)D.Update(data:GetFloat('TimeStep'))end)
 receiver:SubscribeToEvent('KeyDown',function(_,_,data)
  local key=data:GetInt('Key')
  if key==KEY_SPACE then act('pause')elseif key==KEY_RIGHT then act('step')elseif key==KEY_ESCAPE then act('home')end
 end)
 SubscribeToEvent(view.vg,'NanoVGRender','PigstyDemoRender')
 input.mouseVisible=true;hud()
 _G.PigstyTest={World=function()return world end,View=function()return view end,Action=act,Refresh=refresh}
 print('PIGSTY_DEMO_READY native Lua, isolated StockBook, normal 100ms ticks')
end
function D.Update(dt)
 if not world.paused then
  accumulator=accumulator+math.min(dt,.25)
  while accumulator>=Sim.tickSeconds do Sim.Step(world);accumulator=accumulator-Sim.tickSeconds;refresh()end
 end
end
function PigstyDemoRender()
 local ratio=graphics:GetDPR();local width,height=graphics:GetWidth()/ratio,graphics:GetHeight()/ratio
 nvgBeginFrame(view.vg,width,height,ratio)
 P.Rect(view.vg,0,0,width,height,{40,44,35})
 -- Mode A: a fixed native pixel scene, integer physical magnification where it fits.
 local available=width-306;local scale=math.min(available/448,(height-96)/320)
 if scale*ratio>=1 then scale=math.floor(scale*ratio)/ratio end
 local x=math.floor((available-448*scale)/2);local y=math.floor(83+(height-96-320*scale)/2)
 nvgSave(view.vg);nvgTranslate(view.vg,x,y);nvgScale(view.vg,scale,scale)
 Render.Draw(view,world);nvgRestore(view.vg)
 nvgEndFrame(view.vg)
end
function D.Stop()
 _G.PigstyTest=nil
 if receiver then receiver:UnsubscribeFromAllEvents()end
 if node then node:Dispose()end
 UnsubscribeFromEvent('NanoVGRender')
 if view then
  for _,id in pairs(view.artImages)do if id>0 then nvgDeleteImage(view.vg,id)end end
  nvgDelete(view.vg)
 end
 UI.Shutdown();world,view,node,receiver=nil,nil,nil,nil
end
return D
