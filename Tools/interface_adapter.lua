-- SPDX-License-Identifier: AGPL-3.0-only
-- Attach the unchanged game.Interface to the same original authority VM.
return function(host)
 local Interface=require('game.Interface')
 local Normal=require('scheme1.NormalPlay')
 local ui,state
 local function action(kind,value)
  if kind=='placeBuilding'or kind=='placeRoad'or kind=='placeField'or kind=='placeArmy'then action('leaveInspection')end
  if kind=='pause'then state.world.paused=not state.world.paused
  elseif kind=='gameSpeed'then state.gameSpeed=state.gameSpeed==1 and 2 or 1;state.native.authority.speed=state.gameSpeed*2
  elseif kind=='sourceCommand'then
   local ok,why=Normal.SourceCommand(state,value)
   state.message=ok and'已下达命令。'or require('ui.Labels').Translate(why or'无法执行此命令。')
   state.messageUntil=state.world.tick+50;ui.listKey=nil;return ok,why
  elseif kind=='armyCommand'then
   local ids=Normal.SelectedTroops(state)
   if #ids==0 then state.message='请先选择一支队伍。';return end
   if value=='hold'or value=='stop'then return action('sourceCommand',{kind=value,unitIds=ids})end
   Normal.Begin(state,'armyPoint',{order=value,unitIds=ids})
   state.message=value=='attackMove'and'点击敌军目标或选择进攻方向。'or'点击地图选择目的地。'
   ui.drawer=false;Interface.Resize(ui)
  elseif Normal.Action(state,kind,value)then
   ui.listKey=nil
   if kind=='placeBuilding'or kind=='placeRoad'or kind=='placeField'or kind=='placeArmy'then
    ui.drawer=false;Interface.Resize(ui)
   end
  elseif kind=='cameraPan'then state.followUnit=nil
  elseif kind=='unit'then
   local u=state.world.units[value];if not u then return end
   state.sectionFloor=nil;state.selectedId=u.workplaceId;state.cutaway=state.selectedId~=nil;state.followUnit=value;host.Emit(kind,value)
  elseif kind=='mapFocus'then
   action('leaveInspection');state.followUnit=nil;host.Emit(kind,value)
  elseif kind=='overview'then
   state.inspectionReturn=nil;state.followUnit=nil;host.Emit(kind,value)
  elseif kind=='building'then
   local building=state.world.buildings[value];if not building or building.state=='destroyed'then return end
   state.inspectionReturn=state.inspectionReturn or{focusX=state.focusX,focusY=state.focusY,focusZ=state.focusZ,yaw=state.yaw,pitch=state.pitch,span=state.span};state.selectedId=value;state.cutaway=state.world.buildings[value]and state.world.buildings[value].state=='complete';state.selectedUnitId=nil;ui.page='inspect';ui.drawer=true;ui.listKey=nil;host.Emit(kind,value)
  elseif kind=='leaveInspection'then
   if state.inspectionReturn then host.Emit('restoreCamera',state.inspectionReturn)end;state.inspectionReturn=nil;state.cutaway=false;state.sectionFloor=nil;state.selectedId=nil;state.followUnit=nil
  elseif kind=='restartCampaign'then
   local w=state.native.authority;host.Emit(kind,{mode=w.campaign and w.campaign.mode or'peace',difficulty=w.difficulty,seed=w.seed})
  else host.Emit(kind,value)end
 end
 function host.StartTown(value,w,h,dpr)
  host.Size(w,h,dpr);state=value;state.scene=assert(__mk_graphics,'Geometry recording must be enabled before the interface').InteractionScene();state.options=state.options or{};state.options.releaseGame=true
  state.options.peace300Review=state.native.bundledReview==true
  state.lastAutoSave=state.world.tick;state.lastInterfaceTick=state.world.tick;state.options.quality=require('game.Profile').Get().settings.quality
  state.gameSpeed=state.native.authority.speed==4 and 2 or 1;state.inputClock=0;state.selectedTroops={}
  state.focusX,state.focusY,state.focusZ,state.yaw,state.pitch,state.span=0,0,0,30,32,30
  ui=Interface.Create(state,action);state.hud=ui
  host.TownLayout=function()Interface.Resize(ui)end
  host.Extra=function()return{paused=state.world.paused==true,displaySpeed=state.gameSpeed,side=ui.side,modal=ui.modal,page=ui.page,
   drawer=ui.drawer,settings=require('game.Profile').Get().settings,qualityProfile=require('scheme1.VisualQuality').Profile(state),placement=state.placement,strokeMode=not not Normal.StrokeMode(state),cutaway=state.cutaway,sectionFloor=state.sectionFloor,followUnit=state.followUnit,cell=require('scheme1.World').cell,selectedId=state.selectedId,selectedUnitId=state.selectedUnitId,review=state.native.bundledReview==true}end
 end
 function host.RefreshTown(values)
  for key,value in pairs(values or{})do state[key]=value end
  Normal.RefreshStroke(state)
  if state.native and not state.roadStroke and state.placement and state.placement.x and state.lastInterfaceTick~=state.world.tick then Normal.Preview(state,state.placement.x,state.placement.y)end
  state.lastInterfaceTick=state.world.tick
  if state.messageUntil and state.world.tick>state.messageUntil then state.message=nil;state.messageUntil=nil end
  if not state.entryPreparation and not state.loadFailure and not state.world.paused then
   local settings=require('game.Profile').Get().settings
   if settings.autosave and not state.options.conquestReview and not state.options.peace300Review and state.world.tick-(state.lastAutoSave or 0)>=3000 then
    state.lastAutoSave=state.world.tick
    require('game.Persistence').Write(state.native,'auto',{focusX=state.focusX,focusY=state.focusY,focusZ=state.focusZ,span=state.span,yaw=state.yaw,pitch=state.pitch})
   end
  end
  Interface.Refresh(ui)
 end
 -- Pointer geometry is supplied by Unity; all selection/command semantics remain original.
 function host.TownAction(kind,value)action(kind,value);Interface.Refresh(ui)end
 function host.TownPointer(kind,x,y,hitKind,id)
  if kind=='preview'then Normal.Preview(state,math.floor(x+.5),math.floor(y+.5))
  elseif kind=='startStroke'then Normal.StartStroke(state,x,y)
  elseif kind=='extendStroke'then Normal.ExtendStroke(state,x,y)
  elseif kind=='endStroke'then Normal.EndStroke(state)
  elseif kind=='select'then
   if state.placement then
    local p=state.placement
    local w=state.native.authority
    local target=hitKind=='building'and w.buildings[id]or hitKind=='unit'and w.units[id]
    if p.kind=='armyPoint'and p.value.order=='attackMove'and target and target.team=='enemy'then
     local command={kind=hitKind=='building'and'attackBuilding'or'attack',unitIds=p.value.unitIds}
     command[hitKind=='building'and'targetBuildingId'or'targetId']=id
     local okay=action('sourceCommand',command);if okay then Normal.Cancel(state)end
    else Normal.Place(state,math.floor(x+.5),math.floor(y+.5))end
   elseif hitKind=='unit'then
    local w=state.native.authority;local u=w.units[id]
    if u and u.alive and(u.team~='enemy'or require('sim.Exploration').IsVisible(w,u.x,u.y))then
     if(u.team or'player')=='player'and require('sim.Combat').IsSoldier(u)then
      local group=u.squadId and w.squads[u.squadId];local ids={id}
      if group then ids={};for _,member in ipairs(require('sim.Formation').Members(w,group,true))do ids[#ids+1]=member.id end end
      action('selectArmy',ids)
     end
     Interface.SelectPerson(ui,id)
    end
   elseif hitKind=='building'then action('building',id)
   elseif hitKind=='resource'then
    if require('game.ResourceInfo').Resolve(state.native.authority,id)then
     action('leaveInspection');Interface.SelectResource(ui,id)
    end
   else Interface.ClearResource(ui);action('leaveInspection')end
  elseif kind=='rightClick'then
   if state.placement then action('cancelPlacement')
   elseif #(state.selectedTroops or{})>0 then action('armyCommand','attackMove');return host.TownPointer('select',x,y,hitKind,id)end
  end
  Interface.Refresh(ui)
 end
 -- Capture the adopted minimap Render itself; terrain colors, fog and camera rectangle stay original.
 function host.TownThoughts(poses,points,camera)
  for key,value in pairs(camera or{})do state[key]=value end
  local Orbit=require('scheme1.Orbit')
  local frame=Orbit.Frame({state.focusX,state.focusY or .7,state.focusZ},state.yaw,state.pitch,state.span,ui.side,graphics:GetHeight()/math.max(.5,graphics:GetDPR()))
  local projected={}
  for id,p in pairs(poses)do
   local room=state.world.units[id]and state.world.units[id].inBuildingId
   local hidden=room and state.buildings[room]and state.buildings[room].hiddenByInspection
   p.inView=p.visible~=false and not hidden and Orbit.InView(p.position,frame,state.span,graphics:GetWidth()/graphics:GetHeight(),3.5)
   local at=p.position
   projected[string.pack('<fff',at[1],at[2]+1.85,at[3])]=points[id]
  end
  local oldCamera=state.camera
  state.camera={WorldToScreenPoint=function(_,point)
   return assert(projected[string.pack('<fff',point.x,point.y,point.z)],'Unmapped original thought projection')
  end}
  local ok,why=pcall(require('game.UnitThoughts').Update,state,poses)
  state.camera=oldCamera
  if not ok then error(why)end
 end
 function host.TownMinimap()
  local rect=ui.minimap:GetAbsoluteLayout()
  local rows,path,color,stroke={}, {},nil,1
  local names={'nvgSave','nvgRestore','nvgIntersectScissor','nvgBeginPath','nvgRect','nvgRGBA','nvgFillColor','nvgFill','nvgStrokeWidth','nvgStrokeColor','nvgStroke'}
  local old={};for _,name in ipairs(names)do old[name]=_G[name]end
  nvgSave=function()end;nvgRestore=function()end;nvgIntersectScissor=function()end
  nvgBeginPath=function()path={}end
  nvgRect=function(_,x,y,w,h)path[#path+1]={x=x-rect.x,y=y-rect.y,w=w,h=h}end
  nvgRGBA=function(...)return{...}end
  nvgFillColor=function(_,value)color=value end;nvgStrokeColor=nvgFillColor
  nvgStrokeWidth=function(_,value)stroke=value end
  nvgFill=function()for _,r in ipairs(path)do r.color=color;rows[#rows+1]=r end end
  nvgStroke=function()for _,r in ipairs(path)do r.color=color;r.stroke=stroke;rows[#rows+1]=r end end
  local ok,why=pcall(ui.minimap.Render,ui.minimap,{})
  for _,name in ipairs(names)do _G[name]=old[name]end
  if not ok then error(why)end
  return{rect=rect,rows=rows}
 end
 function host.TownGeometry()return __mk_graphics.InteractionGeometry()end
 -- Scene's actual focus function owns legacy/no-camera framing. Only engine/HUD
 -- side effects are scoped out; bounds, footprint, terrain lift and Orbit.Fit run unchanged.
 function host.TownLoadedCamera(savedCamera)
  do
   local Scene=require('scheme1.Scene')
   local focus
   for i=1,100 do local name,value=debug.getupvalue(Scene.Start,i);if name=='focus'then focus=value;break end end
   assert(focus,'Frozen Scene.Start focus contract changed')
   local index,oldCamera
   for i=1,100 do local name,value=debug.getupvalue(focus,i);if name=='cameraUpdate'then index=i;oldCamera=value;break end end
   assert(index,'Frozen Scene.focus cameraUpdate contract changed')
   local Hud=require('scheme1.Hud');local oldRefresh=Hud.Refresh
   local ids=state.world.workflowTown and state.world.workflowTown.buildingIds or require('reborn.Catalog').Keys(state.world.buildings)
   debug.setupvalue(focus,index,function()end);Hud.Refresh=function()end
   local ok,why=pcall(focus,state,ids[11]or ids[1])
   debug.setupvalue(focus,index,oldCamera);Hud.Refresh=oldRefresh
   if not ok then error(why)end
  end
  if type(savedCamera)=='table'then for key,value in pairs(savedCamera)do state[key]=value end end
  Interface.Resize(ui);Interface.Refresh(ui)
  host.Emit('restoreCamera',{focusX=state.focusX,focusY=state.focusY,focusZ=state.focusZ,span=state.span,yaw=state.yaw,pitch=state.pitch})
 end
 function host.TownLoadFailure(message,initial)
  state.message=message;state.messageUntil=state.world.tick+60
  if initial then state.loadFailure=message;state.world.paused=true end
  Interface.Refresh(ui)
 end
 function host.TownSave(slot)Interface.Save(ui,slot);Interface.Refresh(ui)end
 function host.TownBlocks(x,y)return Interface.BlocksInput(ui,x,y)end
 function host.BackTown()Interface.Back(ui);Interface.Refresh(ui)end
 function host.TownPage(page)Interface.OpenPage(ui,page);Interface.Refresh(ui)end
 function host.TownSelectPerson(id)return Interface.SelectPerson(ui,id)end
 function host.TownSelectResource(id)return Interface.SelectResource(ui,id)end
 function host.TownResize(w,h,dpr)host.Size(w,h,dpr);Interface.Resize(ui)end
end
