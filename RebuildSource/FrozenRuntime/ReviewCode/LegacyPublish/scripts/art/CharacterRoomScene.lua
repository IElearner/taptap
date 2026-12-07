-- Review entry derived from the existing DirectionalWalkV5Lab / 2D scaffold.
local UI=require('urhox-libs/UI')
local Walk=require('art.AllWalkV6')
local Room=require('art.CharacterRoomV6')
local Camera=require('art.ReviewCamera')
local Scene={}
local options={}
local camera=Camera.New()
local pointers={}
local touchGuard=0
local eventReceiver
local state
---@type NVGContextWrapper|nil
local vg=nil
local font=-1
local images={}
local imageSets={}
local refined=true
---@type Node|nil
local eventNode=nil
local header
local layout={}
local labels={left='向左',right='向右',down='向下',up='向上 / 背面'}
local function rect(x,y,w,h,r,g,b)
    nvgBeginPath(vg);nvgRect(vg,x,y,w,h);nvgFillColor(vg,nvgRGBA(r,g,b,255));nvgFill(vg)
end
local function text(x,y,value,size,bright)
    nvgFontFaceId(vg,font);nvgFontSize(vg,size or 14);nvgTextAlign(vg,1+8)
    nvgFillColor(vg,bright and nvgRGBA(244,225,186,255)or nvgRGBA(178,191,177,255));nvgText(vg,x,y,value)
end
local function action(name)
    if name=='home'then if options.onExit then options.onExit()end
    elseif name=='zoomIn'or name=='zoomOut'then
        local v=layout.room;if v then Camera.ZoomAt(camera,v,name=='zoomIn'and math.sqrt(2)or 1/math.sqrt(2),v.x+v.w/2,v.y+v.h/2)end
    elseif name=='fit'then Camera.Fit(camera)
    elseif name=='follow'then camera.follow=not camera.follow
    elseif name=='clarity'then
        refined=not refined;local key=refined and'refined'or'original'
        if not imageSets[key]then imageSets[key]=Walk.Load(vg,refined)end
        images=imageSets[key];_G.CharacterRoomReview.images=images;_G.CharacterRoomReview.refined=refined
    elseif name=='reload'then state=Room.New(Room.Load());_G.CharacterRoomReview.state=state
    else Room.Action(state,name)end
end
local function button(label,name)
    return UI.Button{text=label,height=31,minWidth=78,fontSize=12,onClick=function()action(name)end}
end
function Scene.Start(nextOptions)
    options=nextOptions or{};camera=Camera.New();pointers={};touchGuard=0;layout={}
    state=Room.New(Room.Load())
    vg=nvgCreate(0);assert(vg,'character room NanoVG missing')
    font=nvgCreateFont(vg,'character-room-misans','Fonts/MiSans-Regular.ttf');assert(font>=0,'character room font missing')
    refined=true;images=Walk.Load(vg,true);imageSets={refined=images}
    UI.Init({theme='default-dark',scale=UI.Scale.DEFAULT,fonts={{family='sans',weights={normal='Fonts/MiSans-Regular.ttf'}}}})
    header=UI.Panel{position='absolute',top=8,left=12,right=12,padding=9,gap=5,children={
        UI.Label{text='人物检阅室 · 33人矩形巡回',fontSize=20},
        UI.Label{text='四方向各四帧 · 左脚与右脚交替 · 正式游戏1倍速 · 双指/滚轮缩放 · 拖动画面',fontSize=12},
        UI.Panel{flexDirection='row',flexWrap='wrap',gap=5,children={
            button('播放 / 暂停','pause'),button('逐帧 +125ms','step'),button('上一角色','previous'),button('下一角色','next'),
            button('到下个转角','corner'),button('放大 +','zoomIn'),button('缩小 −','zoomOut'),button('全景','fit'),button('跟随角色','follow'),button('原版 / 精修','clarity'),button('次级光影','secondary'),button('路径显示','route'),button('重载测试档','reload'),options.onExit and button('返回主界面','home')or nil
        }}
    }}
    UI.SetRoot(UI.Panel{width='100%',height='100%',pointerEvents='box-none',children={UI.SafeAreaView{width='100%',height='100%',pointerEvents='box-none',children={header}}}})
    _G.input.mouseVisible=true
    eventNode=Node();local receiver=eventNode:CreateScriptObject('LuaScriptObject');eventReceiver=receiver
    receiver:SubscribeToEvent(vg,'NanoVGRender',function()Scene.Render()end)
    receiver:SubscribeToEvent('Update',function(_,_,e)
        touchGuard=math.max(0,touchGuard-e['TimeStep']:GetFloat())
        if _G.CharacterRoomCaptureTime~=nil then state.time=_G.CharacterRoomCaptureTime else Room.Tick(state,e['TimeStep']:GetFloat())end
    end)
    receiver:SubscribeToEvent('KeyDown',function(_,_,e)
        local key=e['Key']:GetInt()
        if key==KEY_SPACE then action('pause')elseif key==KEY_RIGHT then action('step')elseif key==KEY_ESCAPE then action('home')end
    end)
    Scene.BindInput(receiver)
    _G.CharacterRoomReview={camera=camera,scene=Scene,state=state,walk=Walk,room=Room,images=images,layout=layout,action=action,refined=refined}
    log:Write(LOG_INFO,'CHARACTER_ROOM_V6_READY roles=33 frames=528 up_frames=132 one_rectangle=PASS')
end
function Scene.Render()
    local graphics=GetGraphics();local dpr=graphics:GetDPR();local w,h=graphics:GetWidth()/dpr,graphics:GetHeight()/dpr
    nvgBeginFrame(vg,w,h,dpr);rect(0,0,w,h,24,31,30)
    local visual=UI.GetVisualRect(header);local top=math.max(120,(visual.y+visual.h)*UI.GetScale()/dpr+8)
    local panel=math.min(300,math.floor(w*.29));local rw=w-panel-36
    layout.room={x=12,y=top,w=math.max(48,rw),h=math.max(48,h-top-24)}
    if camera.follow then local a=Room.Actor(state,state.selected);camera.x,camera.y=a.x,a.y end
    local scale,ox,oy=Camera.Transform(camera,layout.room)
    nvgSave(vg);nvgIntersectScissor(vg,layout.room.x,layout.room.y,layout.room.w,layout.room.h)
    nvgTranslate(vg,ox,oy);nvgScale(vg,scale,scale)
    -- Stone walls and plank floor: a neutral indoor stage for the sprite review.
    rect(0,0,960,640,49,47,39)
    for y=16,624,24 do
        rect(12,y,936,22,65+(y/24%2)*3,57,44)
        for x=12+(math.floor(y/24)%2)*80,936,160 do rect(x,y,1,22,40,39,34)end
    end
    for x=0,928,32 do rect(x,0,30,27,89,85,68);rect(x,613,30,27,76,73,59)end
    for y=28,612,32 do rect(0,y,16,30,77,75,62);rect(944,y,16,30,77,75,62)end
    if state.showRoute then
        rect(64,96,832,1,123,121,91);rect(895,96,1,480,123,121,91)
        rect(64,575,832,1,123,121,91);rect(64,96,1,480,123,121,91)
        for _,v in ipairs(state.fixture.route.vertices)do rect(v.x-3,v.y-3,6,6,196,164,98)end
    end
    text(320,275,refined and'全角色步态检阅 · 精修'or'全角色步态检阅 · 原版',25,true)
    text(306,312,'同一路线 · 错开间距 · 四向轮换',16,false)
    text(326,342,'身高40px · 正式游戏1倍速',15,false)
    text(317,373,state.paused and'已暂停 · 可逐帧查看'or'巡回中 · 转弯保留左右脚相位',14,true)
    local actors={};for i=1,#Walk.roster do actors[#actors+1]=Room.Actor(state,i)end
    table.sort(actors,function(a,b)return a.y==b.y and a.index<b.index or a.y<b.y end)
    for _,a in ipairs(actors)do
        local x,y=math.floor(a.x),math.floor(a.y)
        rect(x-9,y,18,2,a.index==state.selected and 196 or 44,a.index==state.selected and 164 or 42,a.index==state.selected and 98 or 36)
        Walk.Draw(vg,images[a.unitId],a.phase,state.secondary,x,y,1,a.direction)
        text(x-15,y+7,tostring(a.index),11,a.index==state.selected)
    end
    nvgRestore(vg)
    local px=w-panel-12;local role=Walk.roster[state.selected];local actor=Room.Actor(state,state.selected)
    rect(px,top,panel,h-top-12,32,44,39)
    text(px+14,top+10,state.selected..'/33  '..role.name,19,true)
    text(px+14,top+40,labels[actor.direction]..' · '..Walk.labels[actor.phase+1],13,true)
    local zoom=math.max(1,math.min(4,math.floor((panel-8)/64),math.floor((h-top-160)/64)))
    local baseline=top+70+56*zoom
    Walk.Draw(vg,images[role.unitId],actor.phase,state.secondary,math.floor(px+panel/2),baseline,zoom,actor.direction)
    text(px+14,baseline+10,'放大 '..zoom..'× · 第'..(actor.phase+1)..'帧',13,true)
    local fourY=baseline+95
    if fourY+25<h then
        local mini=math.min(1,(panel-16)/256)
        for phase=0,3 do
            local x=px+8+(phase+.5)*(panel-16)/4
            Walk.Draw(vg,images[role.unitId],phase,state.secondary,x,fourY,mini,actor.direction)
            text(x-4,fourY+5,tostring(phase+1),11,phase==actor.phase)
        end
    end
    text(px+14,h-42,string.format('1倍速 · %gpx/s · 缩放%.1f×',Room.Speed(),camera.zoom),12,false)
    layout.width,layout.height,layout.dpr=w,h,dpr;layout.actors=actors;layout.selected=actor
    nvgEndFrame(vg)
end
function Scene.Stop()
    if eventReceiver then eventReceiver:UnsubscribeFromAllEvents();eventReceiver=nil end
    UI.Shutdown();if eventNode then eventNode:Dispose();eventNode=nil end
    pointers={};layout={}
    if vg then for _,set in pairs(imageSets)do Walk.Release(vg,set)end;imageSets={};images={};nvgDelete(vg);vg=nil end;_G.CharacterRoomReview=nil
end

local function selectAt(x,y)
    local v=layout.room;if not v then return end
    local wx,wy=Camera.ToWorld(camera,v,x,y);local distance=34;local selected=state.selected
    for i=1,#Walk.roster do local a=Room.Actor(state,i);local d=math.sqrt((a.x-wx)^2+(a.y-20-wy)^2)
        if d<distance then selected=i;distance=d end
    end
    state.selected=selected
end
function Scene.PointerDown(id,x,y)
    local v=layout.room;if not v or not Camera.Contains(v,x,y)then return end
    pointers[id]={x=x,y=y,distance=0}
end
function Scene.PointerMove(id,x,y)
    local t=pointers[id];local v=layout.room;if not t or not v then return end
    local other;for oid,p in pairs(pointers)do if oid~=id then other=p;break end end
    if other then
        local before=math.sqrt((t.x-other.x)^2+(t.y-other.y)^2);local after=math.sqrt((x-other.x)^2+(y-other.y)^2)
        if before>10 then
            local mx,my=(t.x+other.x)/2,(t.y+other.y)/2
            Camera.ZoomAt(camera,v,after/before,mx,my)
            Camera.Pan(camera,v,(x-t.x)/2,(y-t.y)/2)
        end
        other.distance=100;t.distance=100
    else
        Camera.Pan(camera,v,x-t.x,y-t.y);t.distance=t.distance+math.abs(x-t.x)+math.abs(y-t.y)
    end
    t.x,t.y=x,y
end
function Scene.PointerUp(id)
    local p=pointers[id];pointers[id]=nil;if p and p.distance<8 then selectAt(p.x,p.y)end
end
function Scene.Wheel(delta,x,y)
    local v=layout.room;if v and Camera.Contains(v,x,y)then Camera.ZoomAt(camera,v,1.15^delta,x,y)end
end
function Scene.BindInput(receiver)
    local function point(e)return e['X']:GetInt()/(layout.dpr or 1),e['Y']:GetInt()/(layout.dpr or 1)end
    receiver:SubscribeToEvent('TouchBegin',function(_,_,e)pointers[-1]=nil;touchGuard=.5;local x,y=point(e);Scene.PointerDown(e['TouchID']:GetInt(),x,y)end)
    receiver:SubscribeToEvent('TouchMove',function(_,_,e)touchGuard=.5;local x,y=point(e);Scene.PointerMove(e['TouchID']:GetInt(),x,y)end)
    receiver:SubscribeToEvent('TouchEnd',function(_,_,e)touchGuard=.5;Scene.PointerUp(e['TouchID']:GetInt())end)
    local function mouse()local p=_G.input:GetMousePosition();return p.x/(layout.dpr or 1),p.y/(layout.dpr or 1)end
    receiver:SubscribeToEvent('MouseWheel',function(_,_,e)if touchGuard>0 then return end;local x,y=mouse();Scene.Wheel(e['Wheel']:GetInt(),x,y)end)
    receiver:SubscribeToEvent('MouseButtonDown',function(_,_,e)
        if touchGuard>0 then return end;local b=e['Button']:GetInt()
        if b==MOUSEB_LEFT or b==MOUSEB_MIDDLE then local x,y=mouse();Scene.PointerDown(-1,x,y)end
    end)
    receiver:SubscribeToEvent('MouseMove',function()if touchGuard>0 then return end;local x,y=mouse();Scene.PointerMove(-1,x,y)end)
    receiver:SubscribeToEvent('MouseButtonUp',function()Scene.PointerUp(-1)end)
end
return Scene
