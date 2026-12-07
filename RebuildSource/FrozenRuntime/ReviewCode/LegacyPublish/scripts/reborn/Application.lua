-- Ordinary game and isolated full-chain scenario share one simulation.
-- Lifecycle follows templates/scaffold-2d.lua; historical art renders below the Widget HUD.
local Game=require('reborn.Game')
local Save=require('reborn.Save')
local C=require('reborn.Catalog')
local Renderer=require('art.Renderer')
local Hud=require('reborn.Hud')
local Military=require('reborn.Military')
local Resources=require('reborn.Resources')
local Geo=require('reborn.Geography')
local RoadBrush=require('reborn.RoadBrush')
local Motion=require('art.Motion')
local App={}
local options={}
local savedCamera
local sessions={}
local mode='normal'
local snoreMuted=false
---@type any
local world,view
local state={hasSession=true,hudVisible=false,panelOpen=false,pages={},selectedUnits={}}
local accumulator,refreshClock=0,0
local performance={seconds=0,frames=0,samples=0}
local placement,roadMode,fieldMode,moveMode,dragging
local roadStroke
local hoverCache={}
local showBuildGrid=false
local touches={}
local eventNode,eventReceiver
local function bind(name,handler)
 eventReceiver:SubscribeToEvent(name,function(_,eventType,eventData)return handler(eventType,eventData)end)
end
local subscribe=assert(_G.SubscribeToEvent)
local runtimeInput=assert(_G.input)
local function notify(ok,message)Hud.Message(message or(ok and'已执行'or'无法执行'));return ok end
local function focus(index)
 if world.workflowTown then
  local t=world.workflowTown;t.group=index
  if index==0 then
   local area=Hud.GetLayout(view.width,view.height,view.dpr).viewport
   view.cameraX,view.cameraY=(world.width+1)/2,(world.height+1)/2
   view.zoom=math.min(area.w/(world.width*40),area.h/(world.height*40))*.94
  else
   local g=t.groups[index];if not g then return end
   local b=world.buildings[g.buildingIds[1]];local door=require('reborn.Space').Door(world.spatial.buildings[b.id])
   view.cameraX,view.cameraY,view.zoom=door.x+2,door.y-1.7,1
  end
  view.initialized=true;return
 end
 if world.buildingAnimationReview then
  local review=world.buildingAnimationReview;index=math.max(1,math.min(#review.groups,index));review.group=index
  local p=review.groups[index].camera
  view.cameraX,view.cameraY,view.zoom=p[1],p[2],p[3];view.initialized=true;return
 end
 if world.buildingTownReview then
  local area=Hud.GetLayout(view.width,view.height,view.dpr).viewport
  world.buildingDesignReview.group=index
  if index==0 then
   view.cameraX,view.cameraY=(world.width+1)/2,(world.height+1)/2
   view.zoom=math.min(1,(area.w-32)/(world.width*40),(area.h-32)/(world.height*40))
  else
   local p=world.buildingDesignReview.groups[index].camera
   view.cameraX,view.cameraY,view.zoom=p[1],p[2],math.min(1,area.w/900,area.h/700)
  end
  view.initialized=true;return
 end
 if world.buildingDesignReview then
  local review=world.buildingDesignReview;index=math.max(1,math.min(#review.groups,index))
  review.group=index;local p=review.groups[index].camera
  local area=Hud.GetLayout(view.width,view.height,view.dpr).viewport
  local fit=math.min(1,area.w/1000,area.h/770)
  view.zoom=fit>=1 and 1 or fit>=.5 and .5 or .25
  view.cameraX,view.cameraY=p[1],p[2];view.initialized=true;return
 end
 if world.sawmillReview then
  local b=world.buildings[world.sawmillReview.buildingId]
  local area=Hud.GetLayout(view.width,view.height,view.dpr).viewport
  view.zoom=math.max(1,math.min(3,math.floor(math.min((area.w-80)/256,(area.h-60)/256))))
  view.cameraX=b.x+2.5;view.cameraY=b.y-.75-Geo.HeightAt(world,b.x+2,b.y+1)
  view.initialized=true;return
 end
 if world.woodcuttersReview then
  local id=index==2 and world.woodcuttersReview.sawmillId or world.woodcuttersReview.hutId
  local b=world.buildings[id];local area=Hud.GetLayout(view.width,view.height,view.dpr).viewport
  local proposed=math.max(.35,math.min(1.5,(area.w-32)/256,(area.h-32)/204))
  local ratio=view.dpr or 1;local snapped=math.floor(proposed*ratio)/ratio
  view.zoom=snapped>=.35 and snapped or proposed
  local modern=b.geometryVersion==23
  view.cameraX=b.x+2.35;view.cameraY=b.y+(modern and .25 or-.25)-Geo.HeightAt(world,b.x+(modern and 2 or 3),b.y+2);view.initialized=true;return
 end
 local positions=mode=='normal'and{{19,12,.8},{17,25,.8},{48,10,.8},{68,35,.8},{47,47,.19}}or{{22,18,.75},{38,29,.7},{55,48,.7},{45,80,.62},{44,48,.19}}
 local p=positions[index]or positions[1];view.cameraX,view.cameraY,view.zoom=p[1],p[2],p[3];view.initialized=true
 if world.mapPlan and world.mapPlan.focus and world.mapPlan.focus[index]then local f=world.mapPlan.focus[index];view.cameraX,view.cameraY,view.zoom=f.x,f.y,f.zoom end
 if (mode=='normal'or world.mapPlan)and world.groundLevels then
  if index==4 and not world.roadWalkReview and world.bridges[1]then view.cameraX,view.cameraY=world.bridges[1].x,world.bridges[1].y end
  view.cameraY=view.cameraY-Geo.HeightAt(world,view.cameraX,view.cameraY)
  if index==5 then local viewport=Hud.GetLayout(view.width,view.height,view.dpr).viewport
   if world.roadWalkReview then view.cameraX,view.cameraY=21,15.5;view.zoom=math.min(viewport.w/(31*40),viewport.h/(15*40))*.92
   else view.cameraX,view.cameraY=(world.width+1)/2,(world.height+1)/2;view.zoom=math.max(.04,math.min(viewport.w/(world.width*40),viewport.h/(world.height*40))*.9)end
  end
 end
end
local function replace(w)
 world=w;world.paused=true;accumulator=0;Hud.world=world;Hud.selectedBuildingId=nil;Hud.selectedResourceId=nil;Hud.squadId=1;state.selectedBuildingId=nil;state.selectedResourceId=nil;state.selectedUnits={};placement,roadMode,fieldMode,moveMode=nil,nil,nil,nil
 showBuildGrid=false
 Hud.Build();focus(1)
end
local function freshWorld()
 if mode=='workflowSawmill44'then
  local Codec=require('platform.Codec');local f=cache:GetFile('saves/workflow-town-v43-review.json')
  if f then local raw=f:ReadString();f:Close();local w=Codec.Decode(raw);Game.Rebind(w);return w end
  return Game.CreateWorkflowTown()
 end
 if mode=='workflowTown'then return Game.CreateWorkflowTown()end
 if mode=='buildingAnimation'then return Game.CreateBuildingAnimationReview()end
 if mode=='buildingTown'then return Game.CreateBuildingTownReview()end
 if mode=='buildingDesign'then return Game.CreateBuildingDesignReview()end
 if mode=='sawmill'then return Game.CreateSawmillReview()end
 if mode=='test'then return Save.Bundled()elseif mode=='interaction'then return Save.Interaction()elseif mode=='roadReview'then return Save.RoadReview()elseif mode=='woodcutters'then return Game.CreateWoodcuttersReview()else return Game.CreateStart()end
end
local function action(kind,value)
 roadStroke=nil
 if kind=='workflowBuilding'and world.workflowTown then
  local b=world.buildings[value];if not b then return false end
  local d=require('reborn.Space').Door(world.spatial.buildings[b.id])
  local p=require('data.WorkflowsV43').buildings[b.type];local e=require('data.WorkflowArtV43').buildings[b.type]
  local bounds=e.bounds or{0,-16,p.canvas[1],p.canvas[2]}
  if b.type=='htSawmill'then bounds=require('data.SawmillV44').bounds end
  Hud.selectedBuildingId=b.id;state.selectedBuildingId=b.id;Hud.Open('inspect')
  local area=Hud.GetLayout(view.width,view.height,view.dpr).viewport
  local fit=math.min(2,(area.w-24)/(bounds[3]-bounds[1]),(area.h-24)/(bounds[4]-bounds[2]))
  view.cameraX=d.x+((bounds[1]+bounds[3])/2-p.door[1])/40
  view.cameraY=d.y+((bounds[2]+bounds[4])/2-p.door[2])/40
  view.zoom=math.max(.5,math.floor(fit));view.initialized=true;return true
 end
 if world.buildingAnimationReview then
  if kind=='animationPhase'then
   local r=world.buildingAnimationReview
   r.forcedPhase=(value=='work'or value=='rest')and value or nil
   require('reborn.BuildingAnimationReview').Step(world);Hud.Build();return true
  end
  if not({home=true,focus=true,pause=true,speed=true,save=true,load=true,reset=true,pixelZoom=true,cancelPlacement=true})[kind]then return notify(false,'请在普通游戏中建设；此处检阅建筑交互。')end
 end
 if world.buildingDesignReview then
  local allowed={home=true,focus=true,designPlacement=true,designSockets=true,designGround=true,designLabels=true,save=true,load=true,reset=true,pixelZoom=true,cancelPlacement=true}
  if not allowed[kind]then return notify(false,'本档用于建筑与人物比例检阅，生产请进入普通游戏。')end
  if kind=='designPlacement'then
   if value=='entrance'or value=='work'or value=='rest'then world.buildingDesignReview.placement=value end
   Hud.Build();return true
  elseif kind=='designSockets'then world.buildingDesignReview.sockets=not world.buildingDesignReview.sockets;return true
  elseif kind=='designGround'then world.buildingDesignReview.neutralGround=not world.buildingDesignReview.neutralGround;Hud.Build();return true end
  if kind=='designLabels'then world.buildingDesignReview.labels=not world.buildingDesignReview.labels;return true end
 end
 if world.roadWalkReview and not({home=true,pause=true,focus=true,save=true,load=true,reset=true,reviewStep=true,speed=true,peopleClarity=true,pixelZoom=true,followBuilder=true,followPerson=true,reviewPerson=true,reviewType=true})[kind]then return notify(false,'本档用于行走检阅，建设请返回普通游戏。')end
 if kind=='home'then if options.onExit then options.onExit()end;return true
 elseif kind=='pause'then world.paused=not world.paused
 elseif kind=='woodStep'and world.woodcuttersReview then
  world.paused=false;Motion.Capture(view,world);Game.Step(world);world.paused=true;accumulator=0;view.renderAlpha=1;view.animationTime=world.tick*Game.stepSeconds
 elseif kind=='woodTransport'and world.woodcuttersReview then
  local saw=world.buildings[world.woodcuttersReview.sawmillId];saw.enabled=not saw.enabled
  return notify(true,saw.enabled and'锯木坊已启用，脚夫会按实际订单取走原木。'or'锯木坊已停用，已在途的运输会完成。')
 elseif kind=='woodFocus'and world.woodcuttersReview then view.followBuilderId=nil;focus(1)
 elseif kind=='woodSound'and world.woodcuttersReview then
  snoreMuted=not snoreMuted;view.woodSoundMuted=snoreMuted;Hud.snoreMuted=snoreMuted;Hud.Build()
 elseif kind=='speed'and world.woodcuttersReview then return notify(true,'伐木屋检阅固定使用正常游戏速度。')
 elseif kind=='woodFollow'and world.woodcuttersReview then
  local b=world.buildings[world.woodcuttersReview.hutId]
  if view.followBuilderId then view.followBuilderId=nil else view.followBuilderId=b.workerId;view.zoom=3 end
 elseif kind=='reviewStep'and world.roadWalkReview then
  world.paused=false;Motion.Capture(view,world);Game.Step(world);world.paused=true;accumulator=0;view.renderAlpha=1;view.animationTime=world.tick*Game.stepSeconds
 elseif kind=='speed'and world.roadWalkReview then return notify(true,'道路检阅固定使用正常游戏速度。')
 elseif kind=='peopleClarity'and world.roadWalkReview then
  view.peopleClarity=not view.peopleClarity;Hud.peopleClarity=view.peopleClarity;Hud.Build()
  return notify(true,view.peopleClarity and'全部 33 个角色已切换精修配色。'or'全部角色已切回保留的原版，可在同一帧比较。')
 elseif kind=='reviewType'and world.roadWalkReview then
  for i,m in ipairs(world.roadWalkReview.members)do if world.units[m.id].type==value then return action('reviewPerson',i-(Hud.reviewPersonIndex or 1))end end
 elseif kind=='reviewPerson'and world.roadWalkReview then
  Hud.reviewPersonIndex=((Hud.reviewPersonIndex or 1)-1+(value or 1))%#world.roadWalkReview.members+1
  view.followBuilderId=world.roadWalkReview.members[Hud.reviewPersonIndex].id
  view.zoom=math.max(1,math.floor(2*view.dpr))/view.dpr;Hud.Refresh()
  return notify(true,'正在检阅：'..world.roadWalkReview.members[Hud.reviewPersonIndex].name)
 elseif kind=='followPerson'and world.roadWalkReview then
  if view.followBuilderId then view.followBuilderId=nil;return notify(true,'已停止跟随，可以自由拖动画面。')end
  view.followBuilderId=world.roadWalkReview.members[Hud.reviewPersonIndex or 1].id
  view.zoom=math.max(1,math.floor(2*view.dpr))/view.dpr
  return notify(true,'正在跟随当前角色，可暂停、单步和切换原版 / 精修。')
 elseif kind=='pixelZoom'then
  local pixels=math.max(1,math.min(math.floor(2*view.dpr),math.floor((value or 1)*view.dpr+.5)))
  view.zoom=pixels/view.dpr
  return notify(true,string.format('每个原图像素显示为 %g 个屏幕像素；地图与人物同比例缩放。',pixels))
 elseif kind=='followBuilder'and world.roadWalkReview then
  for i,m in ipairs(world.roadWalkReview.members)do local u=world.units[m.id];if u.type=='utBuilder'then
   if view.followBuilderId==u.id then view.followBuilderId=nil;return notify(true,'已停止跟随，可以自由拖动画面。')end
   view.followBuilderId=u.id;Hud.reviewPersonIndex=i;break
  end end
  view.zoom=math.max(1,math.floor(2*view.dpr))/view.dpr;Hud.Refresh()
  return notify(true,'正在跟随营造匠。可暂停、单步，切换原版与精修；拖动画面结束跟随。')
 elseif kind=='speed'then world.speed=world.speed==1 and 2 or world.speed==2 and 4 or 1
 elseif kind=='focus'then view.followBuilderId=nil;focus(value)
 elseif kind=='save'then local ok,msg=Save.Write(world);return notify(ok,msg)
 elseif kind=='load'then local w,msg=Save.Read();if w then replace(w);return notify(true,'已读回进度，点击运行接续')end;return notify(false,msg)
 elseif kind=='reset'then replace(freshWorld());return notify(true,'已重载开局；已保存的文件未覆盖')
 elseif kind=='selectSquad'then
  local g=world.squads[value];if not g then return notify(false,'尚未编组军队')end;state.selectedUnits={};for _,uid in ipairs(g.unitIds)do state.selectedUnits[#state.selectedUnits+1]=uid end
  view.cameraX,view.cameraY,view.zoom=g.x,g.y,.95
 elseif kind=='formation'then local g=world.squads[Hud.squadId];if not g then return notify(false,'请先招募军队')end;local ok,msg=Military.Order(world,g.id,g.x,g.y,value,g.facing);return notify(ok,msg or Military.names[value]..'已下达，运行后整队')
 elseif kind=='rotate'then local ok,msg=Military.Rotate(world,Hud.squadId);return notify(ok,msg or'转向已下达')
 elseif kind=='stop'then Military.Stop(world,Hud.squadId);return notify(true,'军队已停止')
 elseif kind=='moveMode'then moveMode=true;placement=nil;roadMode=false;return notify(true,'点击地图空地移动选中的军队')
 elseif kind=='train'then local ok,msg=Game.Train(world,value);if ok then Hud.Build()end;return notify(ok,msg or'已消耗军营装备招募一名士兵')
 elseif kind=='exchange'then local ok,msg=Game.Exchange(world);return notify(ok,msg or'已用真实金锭换取铜板')
 elseif kind=='toggleBuilding'then local b=world.buildings[Hud.selectedBuildingId];if b then b.enabled=not b.enabled;return notify(true,b.enabled and'建筑恢复开工'or'建筑已停工')end
 elseif kind=='place'then placement=value;moveMode=false;roadMode=false;fieldMode=nil;return notify(true,'点击空地建造 '..C.buildings[value].name)
 elseif kind=='road'then roadMode=value=='erase'and'erase'or'stone';placement=nil;fieldMode=nil;moveMode=false;return notify(true,roadMode=='erase'and'逐格取消未开工规划或拆除道路'or'逐格规划道路：营造匠施工，脚夫每格运来 1 石料')
 elseif kind=='field'then fieldMode=value;placement=nil;roadMode=false;moveMode=false;return notify(true,'逐格规划田地，由附近农场或酿酒作坊耕作')
 elseif kind=='buildGrid'then showBuildGrid=not showBuildGrid;return notify(true,showBuildGrid and'施工格线已开启'or'施工格线已关闭')
 elseif kind=='cancelPlacement'then placement,roadMode,fieldMode,moveMode=nil,nil,nil,nil;showBuildGrid=false;return notify(true,'已结束建造，恢复查看地图')
 end
 Hud.Refresh();return true
end
local function click(x,y,right)
 if Hud.Blocks(x,y)or world.roadWalkReview then return end
 local wx,wy,cliff=Renderer.ScreenToWorld(view,x,y);if cliff then notify(false,'岩壁不能直接通行或建造，请使用坡道或桥梁');return end;wx,wy=math.floor(wx+.5),math.floor(wy+.5)
 if wx<1 or wy<1 or wx>world.width or wy>world.height then return end
 if moveMode or right then
  local ok,msg=Military.Order(world,Hud.squadId,wx,wy);moveMode=false;notify(ok,msg or'军队移动命令已下达');return
 elseif placement then
  local b,msg=Game.AddBuilding(world,placement,wx,wy,1,false)
  if b then Hud.selectedBuildingId=b.id;state.selectedBuildingId=b.id;placement=nil;notify(true,'建筑计划已放置，请连接门前道路，等待材料运输')else notify(false,msg)end;return
 elseif roadMode then local ok=Game.AddRoadStamp(world,wx,wy,roadMode);notify(ok,ok and(roadMode=='erase'and'道路已取消或拆除'or'道路已规划，等待施工')or'此格无法铺路');return
 elseif fieldMode then local ok=Game.AddField(world,wx,wy,fieldMode);notify(ok,ok and'田地已规划'or'此格无法规划田地');return end
 for _,b in pairs(world.buildings)do local d=C.Layout(b)
  if wx>=b.x and wx<b.x+d.width and wy>=b.y and wy<b.y+d.height then Hud.selectedBuildingId=b.id;Hud.selectedResourceId=nil;state.selectedBuildingId=b.id;state.selectedResourceId=nil;Hud.Open('inspect');return end
 end
 local picked=Renderer.PickResource and Renderer.PickResource(view,x,y)or Resources.At(world,wx,wy)
 if picked then Hud.selectedResourceId=picked.id;Hud.selectedBuildingId=nil;state.selectedResourceId=picked.id;state.selectedBuildingId=nil;Hud.Open('inspect');return end
 local best,distance
 for id,g in pairs(world.squads)do for _,uid in ipairs(g.unitIds)do local u=world.units[uid];local d=(u.x-wx)^2+(u.y-wy)^2
  if d<3 and(not distance or d<distance)then best,distance=id,d end
 end end
 if best then Hud.squadId=best;action('selectSquad',best);Hud.Open('army')end
end
local function hover(x,y)
 state.buildType=placement;state.placement=nil;state.paintTiles=nil
 if Hud.Blocks(x,y)then return end
 local wx,wy,cliff=Renderer.ScreenToWorld(view,x,y);wx,wy=math.floor(wx+.5),math.floor(wy+.5)
 if placement then
  local signature=table.concat({placement,wx,wy,tostring(cliff),world.nextId,world.roadRevision or 0,world.resourceRevision or 0,world.terrainRevision or 0},':')
  if hoverCache.world~=world or hoverCache.signature~=signature then
   local okay,why=Game.CanBuilding(world,placement,wx,wy)
   hoverCache={world=world,signature=signature,result={x=wx,y=wy,valid=okay and not cliff,reason=why}}
  end
  state.placement=hoverCache.result
 elseif roadMode or fieldMode then
  local okay=Game.CanRoad(world,wx,wy)and not cliff
  if fieldMode then okay=okay and world.terrain[wx..','..wy]=='grass'and not world.roads[wx..','..wy]and not(world.spatial.noBuild or{})[wx..':'..wy]end
  if roadMode then
   local valid,_,cells=Game.CanRoadStamp(world,wx,wy,roadMode);state.paintTiles={}
   for _,p in ipairs(cells)do state.paintTiles[#state.paintTiles+1]={x=p.x,y=p.y,valid=valid and not cliff}end
  else state.paintTiles={{x=wx,y=wy,valid=not not okay}}end
 end
end
local function paintRoad(x,y,from)
 if not roadMode or Hud.Blocks(x,y)then return from end
 local wx,wy,cliff=Renderer.ScreenToWorld(view,x,y)
 if cliff then Hud.Message('岩壁不可直接铺路，请使用坡道或桥梁');return from end
 local target={x=math.floor(wx+.5),y=math.floor(wy+.5)}
 local last,n,why=RoadBrush.Apply(world,Game,from or target,target,roadMode)
 if why then Hud.Message(why)elseif n>0 then Hud.Message(roadMode=='erase'and'道路已取消或拆除。'or'道路已逐格规划，等待营造匠与石料运输。')end
 return last
end
function App.Start(nextOptions)
 options=nextOptions or{}
 performance={seconds=0,frames=0,samples=0}
 mode=options.scenario=='full-chain'and'test'or options.scenario=='terrain-interaction'and'interaction'or options.scenario=='road-walk-review'and'roadReview'or options.scenario=='woodcutters-review'and'woodcutters'or'normal'
 if options.scenario=='sawmill-review'then mode='sawmill'end
 if options.scenario=='building-design'then mode='buildingDesign'end
 if options.scenario=='building-town'then mode='buildingTown'end
 if options.scenario=='building-animation'then mode='buildingAnimation'end
 if options.scenario=='workflow-town'then mode='workflowTown'end
 if options.scenario=='sawmill-v44'then mode='workflowSawmill44'end
 local session=sessions[mode];world=session and session.world or nil;savedCamera=session and session.camera or nil;accumulator=session and session.accumulator or 0
 Save.filename=mode=='test'and(Save.testFilename or'reborn-test-progress-v1.json')or mode=='interaction'and(Save.interactionFilename or'reborn-interaction-progress-v1.json')or mode=='roadReview'and(Save.roadReviewFilename or'reborn-road-walk-progress-v12.json')or(Save.normalFilename or'reborn-game-progress-v1.json')
 if mode=='woodcutters'then Save.filename=Save.woodcuttersFilename end
 if mode=='sawmill'then Save.filename='reborn-sawmill-review-v30.json'end
 if mode=='buildingDesign'then Save.filename='reborn-building-design-v31.json'end
 if mode=='buildingTown'then Save.filename='reborn-building-town-v32.json'end
 if mode=='buildingAnimation'then Save.filename='reborn-building-animation-v35.json'end
 if mode=='workflowTown'then Save.filename='reborn-workflow-town-v43.json'end
 if mode=='workflowSawmill44'then Save.filename='reborn-sawmill-v44-review.json'end
 -- Assets are mounted without the legacy assets/ prefix in the active art integration.
 local message
 if options.loadSaved then local restored,why=Save.Read();if restored then world=restored;else message=why end end
 world=world or freshWorld();assert(Game.Check(world));view=Renderer.Create();view.peopleClarity=true
 view.woodSoundMuted=snoreMuted;Hud.snoreMuted=snoreMuted
 if savedCamera then view.cameraX,view.cameraY,view.zoom=savedCamera.x,savedCamera.y,savedCamera.zoom;view.initialized=true else focus(mode=='buildingTown'and 0 or mode=='roadReview'and 2 or 1)end
 Hud.Init(world,action)
 if world.workflowTown then world.paused=false;Hud.Open('regions');focus(1);Hud.Message('34 类基础建筑 · 真实库存与物流 · 正常速度。区域导览可定位每座建筑，支持暂停和缩放。')end
 if mode=='workflowSawmill44'then
  for _,b in pairs(world.buildings)do if b.type=='htSawmill'then action('workflowBuilding',b.id);break end end
  Hud.Message('锯木坊重构检阅：原木取料、侧向锯木、成品入架、进屋休息；正常速度。')
 end
 if world.buildingAnimationReview then Hud.Open('regions');focus(1);Hud.Message('26 类建筑：工作与休息轮流播放。食堂六席、扩大猪栏、原有 40 像素人物。')end
 if world.buildingDesignReview then
  Hud.Open('regions');focus(world.buildingDesignReview.group)
  Hud.Message(world.buildingTownReview and'原地图 · 34 类建筑已建好 · 人物原地站立。可缩放、拖动和查看各分区。'or'34 类建筑 · 原有 40 像素人物。可切换分区、工作位置和休息位置检阅。')
 end
 if world.sawmillReview then
  Hud.selectedBuildingId=world.sawmillReview.buildingId;state.selectedBuildingId=Hud.selectedBuildingId
  Hud.Open('inspect');Hud.Message('锯木坊实际生产中。原木与木板显示读取建筑库存。')
  focus(1)
 end
 if world.woodcuttersReview then
  Hud.selectedBuildingId=world.woodcuttersReview.hutId;state.selectedBuildingId=Hud.selectedBuildingId
  Hud.Open('inspect');Hud.Message('初始4原木＋实际交回1原木。人物在屋侧小憩，随后正常出工；可启用锯木坊观察取木。')
  if not savedCamera then focus(1)end
 end
 if world.roadWalkReview then Hud.peopleClarity=view.peopleClarity end
 if message then Hud.Message(message)elseif mode=='roadReview'then Hud.Message('33 个角色正在正常速度循环行走。路线可切换视角；支持暂停、单步与缩放。')elseif mode=='interaction'then Hud.Message('检阅档已实际运行施工与采集。可继续运行，或进入建造菜单拖动铺路。')end
 runtimeInput.mouseVisible=true
 subscribe(view.vg,'NanoVGRender','RebornRender')
 eventNode=_G.Node();eventReceiver=eventNode:CreateScriptObject('LuaScriptObject')
 bind('Update',RebornUpdate);bind('MouseButtonDown',RebornMouseDown);bind('MouseButtonUp',RebornMouseUp);bind('MouseMove',RebornMouseMove);bind('MouseWheel',RebornWheel);bind('KeyDown',RebornKey)
 bind('TouchBegin',RebornTouchBegin);bind('TouchMove',RebornTouchMove);bind('TouchEnd',RebornTouchEnd)
 -- Controlled validation uses the same commands as the visible UI, never a second simulation.
 _G.RebornTest={World=function()return world end,View=function()return view end,Restore=replace,Action=action,Click=click,Save=Save,Hud=Hud}
 print('REBORN_READY scenario='..tostring(world.scenario)..' tick='..world.tick)
end
function RebornRender()
 if view.followBuilderId then local u=world.units[view.followBuilderId];if u then
  local p=Motion.Position(view,world,u)or u;view.cameraX=p.x;view.cameraY=p.y-Geo.HeightAt(world,p.x,p.y)
 end end
 state.buildType=placement;if not placement then state.placement=nil end;if not roadMode and not fieldMode then state.paintTiles=nil end;state.gridMode=showBuildGrid and not not(roadMode or fieldMode);Renderer.Render(view,world,state)
end
function RebornUpdate(_,eventData)
 local rawDt=eventData['TimeStep']:GetFloat();local dt=math.min(.25,rawDt);refreshClock=refreshClock+dt
 if performance.samples<3 then
  performance.seconds=performance.seconds+rawDt;performance.frames=performance.frames+1
  if performance.seconds>=10 then
   print('REBORN_PERF fps='..math.floor(performance.frames/performance.seconds+.5)..' flora_chunks='..tostring(view.floorFlora and view.floorFlora.count or 0))
   performance.samples=performance.samples+1;performance.seconds=0;performance.frames=0
  end
 end
 if not world.paused then
  accumulator=accumulator+dt*world.speed;local steps=0
  while accumulator>=Game.stepSeconds and steps<8 do if world.roadWalkReview then Motion.Capture(view,world)end;Game.Step(world);accumulator=accumulator-Game.stepSeconds;steps=steps+1 end
 end
 if refreshClock>.25 then Hud.Refresh();refreshClock=0 end
 view.renderAlpha=world.roadWalkReview and math.min(1,accumulator/Game.stepSeconds)or nil
 view.animationTime=world.tick*Game.stepSeconds+accumulator
 require('art.WoodcutterAudio').Update(view,world)
end
function RebornMouseDown(_,eventData)
 local button=eventData['Button']:GetInt();local p=runtimeInput:GetMousePosition();local dpr=view.dpr
 if button==_G.MOUSEB_MIDDLE then dragging=not Hud.Blocks(p.x/dpr,p.y/dpr);if dragging then view.followBuilderId=nil end
 elseif button==_G.MOUSEB_LEFT then if roadMode then roadStroke=paintRoad(p.x/dpr,p.y/dpr)else click(p.x/dpr,p.y/dpr,false)end
 elseif button==_G.MOUSEB_RIGHT then click(p.x/dpr,p.y/dpr,true)end
end
function RebornMouseUp()dragging=false;roadStroke=nil end
function RebornMouseMove(_,e)
 if dragging then view.cameraX=view.cameraX-e['DX']:GetInt()/view.dpr/(40*view.zoom);view.cameraY=view.cameraY-e['DY']:GetInt()/view.dpr/(40*view.zoom)
 elseif roadStroke and roadMode then local p=runtimeInput:GetMousePosition();roadStroke=paintRoad(p.x/view.dpr,p.y/view.dpr,roadStroke)end
 local p=runtimeInput:GetMousePosition();hover(p.x/view.dpr,p.y/view.dpr)
end
function RebornWheel(_,e)
 local p=runtimeInput:GetMousePosition();if Hud.Blocks(p.x/view.dpr,p.y/view.dpr)then return end
 view.zoom=math.max(.04,math.min(2,view.zoom*(e['Wheel']:GetInt()>0 and 1.15 or 1/1.15)))end
function RebornKey(_,e)
 local key=e['Key']:GetInt()
 if key==_G.KEY_SPACE then action('pause')elseif key==_G.KEY_F5 then action('save')elseif key==_G.KEY_F9 then action('load')
 elseif key>=49 and key<=53 then action('focus',key-48)
 elseif key==_G.KEY_ESCAPE then if placement or moveMode or roadMode or fieldMode then action('cancelPlacement')else Hud.Close()end end
end
function RebornTouchBegin(_,e)
 local id=e['TouchID']:GetInt();local x,y=e['X']:GetInt()/view.dpr,e['Y']:GetInt()/view.dpr
 touches[id]={x=x,y=y,startX=x,startY=y,blocked=Hud.Blocks(x,y),distance=0};hover(x,y)
 if roadMode and not touches[id].blocked then touches[id].roadPending=true end
end
function RebornTouchMove(_,e)
 local id=e['TouchID']:GetInt();local t=touches[id];if not t or t.blocked then return end
 local x,y=e['X']:GetInt()/view.dpr,e['Y']:GetInt()/view.dpr
 local other;for oid,o in pairs(touches)do if oid~=id and not o.blocked then other=o;break end end
 if other then
  local before=math.sqrt((t.x-other.x)^2+(t.y-other.y)^2);local after=math.sqrt((x-other.x)^2+(y-other.y)^2)
  if before>10 then view.zoom=math.max(.04,math.min(2,view.zoom*after/before))end
  other.distance=100;t.distance=100
 elseif roadMode then
  if not t.painted and math.abs(x-t.startX)+math.abs(y-t.startY)>4 then t.road=paintRoad(t.startX,t.startY);t.painted=true end
  if t.painted then t.road=paintRoad(x,y,t.road)end
  t.distance=t.distance+math.abs(x-t.x)+math.abs(y-t.y)
 else
  view.followBuilderId=nil
  view.cameraX=view.cameraX-(x-t.x)/(40*view.zoom);view.cameraY=view.cameraY-(y-t.y)/(40*view.zoom);t.distance=t.distance+math.abs(x-t.x)+math.abs(y-t.y)
 end
 t.x,t.y=x,y;hover(x,y)
end
function RebornTouchEnd(_,e)
 local id=e['TouchID']:GetInt();local t=touches[id];touches[id]=nil
 if t and not t.blocked and not t.painted and t.distance<8 then click(t.x,t.y,false)end
end
function App.Stop()
 placement,roadMode,fieldMode,moveMode=nil,nil,nil,nil;showBuildGrid=false
 if view then savedCamera={x=view.cameraX,y=view.cameraY,zoom=view.zoom}end
 sessions[mode]={world=world,camera=savedCamera,accumulator=accumulator}
 if eventReceiver then eventReceiver:UnsubscribeFromAllEvents()end
 if view then UnsubscribeFromEvent('NanoVGRender')end
 require('art.WoodcutterAudio').Release(view)
 Hud.Shutdown();Renderer.Dispose(view);view=nil
 if eventNode then eventNode:Remove();eventNode=nil;eventReceiver=nil end
 dragging=false;roadStroke=nil;touches={};_G.RebornTest=nil
end
function App.HasSession()return world~=nil end
return App
