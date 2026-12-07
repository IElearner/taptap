-- Original native-pixel actors. No camera ownership or simulation mutation.
local Atlas=require('art.actor.Atlas')
local D=require('data.Definitions')
local Styles=require('art.Style')
local professionBase={utForester='utWoodcutter',utStonecutter='utStonemason',utSaltWorker='utMiner',utBrewer='utBaker',utMoneyChanger='utMetallurgist'}
local P=require('art.Draw')
local Native=require('art.NativePeople')
local A={NativeHeight=34,CanvasSize=48}
local actionIndex,dirIndex,toolIndex={},{},{}
for i,v in ipairs(Atlas.actions)do actionIndex[v]=i-1 end
for i,v in ipairs(Atlas.directions)do dirIndex[v]=i-1 end
for i,v in ipairs(Atlas.tools)do toolIndex[v]=i-1 end
local ranged={utBowman=true,utCrossbowman=true,utRogue=true}
local defaultTool={utForester='shovel',utStonecutter='hammer',utSaltWorker='pick',utBrewer='food',utMoneyChanger='hammer',utBuilder='hammer',utWoodcutter='axe',utMiner='pick',utStonemason='pick',utFarmer='scythe',utFisher='rod',utCarpenter='hammer',utSmith='hammer',utMetallurgist='hammer',utMilitia='axe',utBowman='bow',utRogue='bow',utCrossbowman='crossbow',utSwordFighter='sword',utLanceCarrier='spear',utPikeman='spear',utKnight='sword',utScout='sword'}
local workAction={utForester='plant',utStonecutter='build',utSaltWorker='dig',utBrewer='build',utMoneyChanger='build',utWoodcutter='chop',utFarmer='harvest',utFisher='fish',utBuilder='build',utMiner='dig',utStonemason='dig'}
local function semantic(u,raw,phase)
 if u.alive==false or raw=='uaDie'or raw=='die'then return'death'end
 if raw=='uaWalk'or raw=='uaWalkArm'or raw=='uaWalkTool'or raw=='uaWalkTool2'or raw=='uaWalkBooty'or raw=='uaWalkBooty2'or raw=='walk'then return u.carry and'carry'or'walk'end
 if raw=='uaEat'or raw=='eat'then return'eat'end
 if raw=='attack'then return ranged[u.type]and'ranged'or'melee'end
 if raw=='uaWork'or raw=='uaWork1'or raw=='uaWork2'or raw=='uaWorkEnd'then
  if phase=='prepare'and u.type=='utFisher'then return'fish'end
  if(D.units[u.type]or{}).isSoldier then return ranged[u.type]and'ranged'or'melee'end
  if u.type=='utWoodcutter'then return u.action=='plant'and'plant'or'chop'end
  if u.type=='utFarmer'then return raw=='uaWork1'and'sow'or'harvest'end
  return workAction[u.type]or'build'
 end
 if raw=='fieldwork'then return'dig'end
 if raw=='work'then return workAction[u.type]or'build'end
 return actionIndex[raw]and raw or'idle'
end
local function originalAction(u,action)
 if action=='walk'or action=='carry'then return'uaWalk'end
 if action=='death'then return'uaDie'end
 if action=='eat'then return'uaEat'end
 if action=='sow'then return'uaWork1'end
 return u.workAnimation or'uaWork'
end
-- Public ABI is u.visualAnimation, version 1. All fallbacks below read real task clocks.
function A.Resolve(u,w,override,directionOverride)
 local v=override or u.visualAnimation
 if v and v.version~=1 then v=nil end
 local raw=v and v.action or u.action or'idle'
 local direction=directionOverride or(v and v.direction)or u.direction or'S';if not dirIndex[direction]then direction='S'end
 local action=semantic(u,raw,v and v.phase)
 if (action=='walk'or action=='carry')and v and v.renderCarry then action=v.carryWare and'carry'or'walk'
 elseif action=='walk'and v and v.carryWare then action='carry'end
 local count=v and v.frameCount
 local original=originalAction(u,action)
 local counts=((D.units[u.type]or{}).animationCounts or{})[original]
 count=math.max(1,count or(counts and counts[direction])or 8)
 local elapsed=v and v.elapsedTicks
 if elapsed==nil then
  local t=u.task
  if action=='melee'or action=='ranged'then elapsed=u.fightPhase or 0
  elseif action=='walk'or action=='carry'then elapsed=u.walkAnimationTicks or 0
  elseif t then elapsed=t.elapsed or t.progress or t.workProgress or t.prepareTicks or 0
  elseif u.deliveryId and w.deliveries then local delivery=w.deliveries[u.deliveryId];elapsed=delivery and delivery.progress or 0
  else elapsed=0 end
 end
 local fi=v and v.frameIndex0
 if fi==nil then fi=elapsed%count end
 -- Legacy boolean stillFrame means hold the provided frameIndex0. false never becomes a number.
 if v and type(v.stillFrame)=='number'then fi=v.stillFrame end
 if action=='idle'then fi=0 end
 if v and v.paused and v.frameIndex0==nil then fi=0 end
 if action=='death'and not v then fi=count-1 end
 local visual=math.min(7,math.max(0,math.floor(fi*8/count)))
 if v and v.loop==false and(v.stillFrame==nil or v.stillFrame==false)and elapsed>=(v.durationTicks or count)then visual=7 end
 local index=(actionIndex[action]*8+dirIndex[direction])*8+visual
 local carry=v and v.carryWare or(u.carry and u.carry.ware)
 if v and v.renderCarry then carry=v.carryWare end
 local tool=v and v.toolSemantic
 if not tool or not toolIndex[tool]then
  tool=action=='dig'and(u.type=='utMiner'and'pick'or'shovel')or action=='plant'and'shovel'or action=='sow'and'seed'or action=='eat'and'food'or action=='ranged'and(ranged[u.type]and defaultTool[u.type]or'bow')or defaultTool[u.type]
 end
 if action=='idle'or action=='walk'or action=='carry'or action=='pickup'or action=='putdown'or action=='hit'or action=='death'then
  local armedWalk=raw=='uaWalkTool'or raw=='uaWalkTool2'or raw=='uaWalkArm'
  local explicitTool=v and toolIndex[v.toolSemantic]
  if not armedWalk and not explicitTool and not(u.alive~=false and(D.units[u.type]or{}).isSoldier)then tool=nil end
 end
 if carry then tool=nil end
 local hidden=u.hidden or u.inside or(u.inBuildingId and action~='eat')or u.visible==false
 if v and v.visibility then hidden=v.visibility=='inside'or v.visibility=='hidden' end
 return{action=action,direction=direction,frame=visual,index=index,pose=Atlas.poses[tostring(index)],tool=tool,carryWare=carry,visible=not hidden,source=v and'visualAnimation'or'task-fallback',frameCount=count,frameIndex0=fi}
end
local function handle(view,path)
 view.actorImages=view.actorImages or{}
 local id=view.actorImages[path]
 if id==nil then id=nvgCreateImage(view.vg,path,32);view.actorImages[path]=id end
 return id
end
local function blit(view,path,sx,sy,iw,ih,x,y,z,rootX,rootY,alpha,tint)
 local id=handle(view,path);if not id or id<=0 then return false end
 local left=x-rootX*z;local top=y-rootY*z;local vg=view.vg
 nvgBeginPath(vg);nvgRect(vg,left,top,48*z,48*z)
 if tint then nvgFillPaint(vg,nvgImagePatternTinted(vg,left-sx*z,top-sy*z,iw*z,ih*z,0,id,P.Color(tint)))else nvgFillPaint(vg,nvgImagePattern(vg,left-sx*z,top-sy*z,iw*z,ih*z,0,id,alpha or 1))end;nvgFill(vg)
 return true
end
local wareColors={wtCopper={215,154,57},wtRawMeat={195,101,100},wtCuredMeat={136,62,48},wtSaltFish={155,164,134},wtSalt={225,235,218},wtBrine={106,163,175},wtGrapes={119,86,147},wtRawStone={170,161,143},wtStone={144,148,139},wtCoal={62,63,64},wtGold={221,175,67},wtIron={154,169,169},wtBread={194,135,62},wtCorn={194,168,100},wtFlour={211,198,153},wtWine={126,72,92},wtFish={115,159,168},wtTrunk={134,92,51},wtTimber={180,138,81}}
-- Cargo is drawn independently of body and tools and follows the paired hand anchor.
local function cargo(view,x,y,ware,z)
 local c=wareColors[ware]or{157,122,81};local vg=view.vg
 if ware=='wtTrunk'or ware=='wtTimber'then
  P.Rect(vg,x-11*z,y-3*z,22*z,7*z,{63,48,32});P.Rect(vg,x-10*z,y-3*z,20*z,5*z,c)
  P.Rect(vg,x-9*z,y-2*z,2*z,4*z,{219,179,112});P.Rect(vg,x-5*z,y-2*z,14*z,z,{207,164,98})
 elseif ware=='wtBread'then
  P.Poly(vg,{x-6*z,y+2*z,x-6*z,y-z,x-3*z,y-4*z,x+3*z,y-4*z,x+6*z,y-z,x+6*z,y+2*z,x+3*z,y+4*z,x-3*z,y+4*z},{119,73,35})
  P.Poly(vg,{x-5*z,y-z,x-2*z,y-3*z,x+3*z,y-3*z,x+5*z,y,x+4*z,y+2*z,x-4*z,y+2*z},c)
  for i=-2,2,2 do P.Line(vg,x+i*z,y-2*z,x+(i-1)*z,y,{240,196,112},z)end
 elseif ware=='wtStone'then
  P.Poly(vg,{x-6*z,y+3*z,x-7*z,y-z,x-3*z,y-5*z,x+2*z,y-4*z,x+4*z,y-z,x+7*z,y,x+5*z,y+4*z},c)
  P.Poly(vg,{x-6*z,y-z,x-3*z,y-4*z,x+z,y-3*z,x-z,y}, {187,190,171})
  P.Line(vg,x+z,y-z,x+4*z,y+3*z,{104,111,107},z)
 elseif ware=='wtRawMeat'then
  P.Poly(vg,{x-6*z,y-3*z,x-z,y-5*z,x+6*z,y-2*z,x+5*z,y+4*z,x-4*z,y+4*z},c);P.Rect(vg,x-2*z,y-2*z,3*z,4*z,{234,191,167})
 elseif ware=='wtCuredMeat'then
  for j=-1,1 do P.Rect(vg,x+(j*4-1)*z,y-5*z,3*z,10*z,c);P.Line(vg,x+(j*4)*z,y-4*z,x+(j*4)*z,y+3*z,{210,158,108},z)end
  P.Line(vg,x-6*z,y-5*z,x+6*z,y-5*z,{196,172,118},z)
 elseif ware=='wtSaltFish'then
  P.Poly(vg,{x-7*z,y,x-3*z,y-3*z,x+4*z,y-2*z,x+8*z,y-4*z,x+7*z,y+4*z,x+3*z,y+z,x-z,y+3*z},c)
  for j=-3,3,3 do P.Line(vg,x+j*z,y-2*z,x+(j-1)*z,y+2*z,{229,226,193},z)end
 elseif ware=='wtFish'then
  P.Poly(vg,{x-7*z,y,x-3*z,y-3*z,x+3*z,y-2*z,x+6*z,y-z,x+9*z,y-4*z,x+8*z,y+4*z,x+5*z,y+z,x-z,y+3*z},c)
  P.Line(vg,x-4*z,y-z,x+3*z,y-z,{187,207,187},z);P.Rect(vg,x-5*z,y-z,z,z,{34,45,41})
 elseif ware=='wtWine'then
  P.Poly(vg,{x-2*z,y-6*z,x+2*z,y-6*z,x+2*z,y-3*z,x+5*z,y-z,x+5*z,y+4*z,x+3*z,y+5*z,x-3*z,y+5*z,x-5*z,y+3*z,x-5*z,y-z,x-2*z,y-3*z},{119,83,48})
  P.Rect(vg,x-3*z,y-z,6*z,4*z,c);P.Rect(vg,x-2*z,y-6*z,4*z,z,{210,183,126})
 elseif ware=='wtCopper'then
  -- Copper cash: square centres and a red cord distinguish money from ore/ingots.
  for j=-1,1 do P.Rect(vg,x+(j*4-3)*z,y-4*z,6*z,7*z,{191,125,48});P.Rect(vg,x+(j*4-2)*z,y-3*z,4*z,5*z,{226,176,77});P.Rect(vg,x+j*4*z,y-z,z,2*z,{65,57,39})end
  P.Line(vg,x-5*z,y+2*z,x+5*z,y+2*z,{141,56,39},z)
 elseif ware=='wtIron'or ware=='wtGold'then
  P.Poly(vg,{x-6*z,y+3*z,x-4*z,y-3*z,x+4*z,y-3*z,x+6*z,y+3*z},c)
  P.Line(vg,x-3*z,y-2*z,x+3*z,y-2*z,{math.min(255,c[1]+30),math.min(255,c[2]+30),math.min(255,c[3]+30)},z)
 elseif ware=='wtCorn'or ware=='wtFlour'then
  P.Poly(vg,{x-3*z,y-8*z,x+3*z,y-8*z,x+3*z,y-5*z,x+6*z,y+2*z,x+4*z,y+5*z,x-4*z,y+5*z,x-6*z,y+2*z,x-3*z,y-5*z},c)
  P.Line(vg,x-3*z,y-5*z,x+3*z,y-5*z,{99,77,45},z);P.Line(vg,x-3*z,y,x-3*z,y+3*z,{237,216,168},z)
 else
  P.Rect(vg,x-6*z,y-4*z,12*z,9*z,{65,55,43});P.Rect(vg,x-5*z,y-4*z,10*z,7*z,c)
  P.Rect(vg,x-4*z,y-3*z,8*z,z,{math.min(255,c[1]+37),math.min(255,c[2]+32),math.min(255,c[3]+22)})
  P.Rect(vg,x-4*z,y-2*z,z,5*z,{96,73,44});P.Rect(vg,x+3*z,y-2*z,z,5*z,{96,73,44})
 end
end
function A.Draw(view,u,w,state)
 state=state or{};local position=state.actorPosition
 local r=A.Resolve(u,w,(position and position.animation)or state.actorAnimation,position and position.direction)
 if position and r.action=='eat'then r.visible=true end
 if not r.visible then return r end
 assert(view.project,'Actors.Draw requires the shared view.project world projection')
 local x,y=view.project(position and position.x or u.x,position and position.y or u.y,position and position.z or 0);local z=view.actorScale or view.zoom or 1
 local index=r.index;local sx=index%Atlas.columns*48;local sy=math.floor(index/Atlas.columns)*48
 local chosen=state.selectedUnitId==u.id
 if view.actorSelectionState==state then chosen=chosen or view.actorSelection[u.id]
 else for _,id in ipairs(state.selectedUnits or{})do if id==u.id then chosen=true;break end end end
 if chosen then
  nvgBeginPath(view.vg);nvgEllipse(view.vg,x,y+z,10*z,4*z);nvgStrokeColor(view.vg,P.Color({244,213,116}));nvgStrokeWidth(view.vg,math.max(1,z));nvgStroke(view.vg)
 end
 local def=D.units[u.type]or{};local maximum=def.combat and def.combat.hp or def.hp
 if u.alive and def.isSoldier and u.hp and maximum and(chosen or u.state=='fighting'or u.hp<maximum)then
  local fraction=math.max(0,math.min(1,u.hp/maximum));local tone=(u.team or'player')=='enemy'and{202,104,83}or{141,191,126}
  P.Rect(view.vg,x-10*z,y-39*z,20*z,3*z,{28,34,29});P.Rect(view.vg,x-10*z,y-39*z,20*z*fraction,3*z,tone)
 end
 local base=professionBase[u.type];local path=Atlas.sheets[u.type]or Atlas.sheets[base]or Atlas.sheets.utSerf
 local tint=base and not Atlas.sheets[u.type]and Styles.coats[u.type];if tint then tint={math.min(255,tint[1]+65),math.min(255,tint[2]+65),math.min(255,tint[3]+65)}end
 local pose=r.pose
 local native=w.schema=='reborn-world-1'and Native.Has(u.type)
 local woodOutfit=native and require('reborn.WoodcutterRest').Outfit(w,u)
 local woodChop=native and require('reborn.WoodcutterChop').Active(w,u,r)
 -- Back-facing cargo is behind the shoulders; forward-facing cargo covers hands.
 local back=r.direction=='N'or r.direction=='NE'or r.direction=='NW'
 local function drawCargo()if r.carryWare and woodOutfit~='log'then cargo(view,x+(native and 0 or pose.cargo[1]-24)*z,y+(native and-13 or pose.cargo[2]-42)*z,r.carryWare,z)end end
 if back then drawCargo()end
 if native then Native.Draw(view,u,w,r,x,y,z)else blit(view,path,sx,sy,Atlas.width,Atlas.height,x,y,z,24,42,nil,tint)end
 local showTool=not native or u.type~='utBuilder'and r.action~='idle'and r.action~='walk'and r.action~='carry'
 if showTool and not woodOutfit and not woodChop and r.tool and toolIndex[r.tool]then
  local grip=pose.grip;blit(view,'art/actors/tools.png',pose.toolAngle*48,toolIndex[r.tool]*48,1536,#Atlas.tools*48,x+(grip[1]-24)*z,y+(grip[2]-42)*z,z,24,28)
 end
 if not back then drawCargo()end
 if u.waitReason then P.Rect(view.vg,x-z,y-40*z,2*z,4*z,{245,207,103})end
 return r
end
function A.Release(view)
 Native.Release(view)
 for _,id in pairs(view.actorImages or{})do if id and id>0 then nvgDeleteImage(view.vg,id)end end
 view.actorImages=nil
end
return A
