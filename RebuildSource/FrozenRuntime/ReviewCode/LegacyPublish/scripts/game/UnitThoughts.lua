-- Actual needs only: no text labels, no inventory guesses and no UI hit targets.
local UI=require('urhox-libs/UI')
local D=require('data.Definitions')
local Rules=require('data.ConstructionRules')
local Art=require('game.Art')
local T={}
local hungry=D.constants.UNIT_MIN_CONDITION or 360
function T.Kind(w,u)
 if not u or not u.alive or(u.team or'player')~='player'or(D.units[u.type]or{}).kind=='animal'then return end
 local meal=u.hungerTask
 if u.state=='eating'or meal and(meal.phase=='eat'or meal.phase=='select'and meal.seat)then return end
 if meal and(meal.phase=='exitHome'or meal.phase=='travel'or meal.phase=='enterInn')or(u.condition or hungry)>=0 and(u.condition or hungry)<hungry then return'bread' end
 if u.type~='utBuilder'or u.hungerTask or u.carry or u.deliveryId then return end
 local task=u.task
 if task and task.kind=='field'then
  local field=w.fields[task.key]
  if field and field.kind=='wine'and not field.materialConsumed and((field.inventory or{}).wtTimber or 0)==0 and(field.workTicks or 0)>=Rules.wineDigTicks and math.abs(u.x-field.x)<.001 and math.abs(u.y-field.y)<.001 then return'timber'end
  return
 end
 if task or u.path or u.retraining or u.action=='walk'then return end
 local wait=u.constructionWait;local b=wait and w.buildings[wait.buildingId];local c=b and b.construction
 if not c or b.state=='complete'or b.state=='destroyed'or b.enabled==false or c.phase=='prepare'or(c.reserve or 0)>0 then return end
 local def=D.houses[b.type];local h=#def.footprint;local width=0;for _,row in ipairs(def.footprint)do width=math.max(width,#row)end
 if u.x<b.x-2 or u.x>b.x+width+1 or u.y<b.y-2 or u.y>b.y+h+1 then return end
 local wood=(c.required.wtTimber or 0)*Rules.reservePerMaterial
 local ware=(c.progressEffort or 0)<wood and'wtTimber'or'wtStone'
 if(c.required[ware]or 0)>0 and(b.inventory[ware]or 0)-((b.reservedOut or{})[ware]or 0)<=0 then return ware=='wtTimber'and'timber'or'stone'end
end
local function bubble(layer,index)
 local ink={100,70,38,255};local paper={244,231,198,250}
 local icon=UI.Panel{position='absolute',left=14,top=4,width=21,height=21,backgroundFit='contain',pointerEvents='none'}
 local root=UI.Panel{id='unit-thought-'..index,position='absolute',width=44,height=41,visible=false,pointerEvents='none',children={
  UI.Panel{position='absolute',left=8,top=0,width=34,height=29,borderRadius=12,backgroundColor=paper,borderColor=ink,borderWidth=1,pointerEvents='none'},
  UI.Panel{position='absolute',left=5,top=28,width=6,height=6,borderRadius=3,backgroundColor=paper,borderColor=ink,borderWidth=1,pointerEvents='none'},
  UI.Panel{position='absolute',left=1,top=35,width=3,height=3,borderRadius=2,backgroundColor=paper,pointerEvents='none'},icon}}
 layer:AddChild(root);return{root=root,icon=icon}
end
function T.Create(h)
 h.thoughtLayer=UI.Panel{id='unit-thought-layer',position='absolute',left=0,right=0,top=0,bottom=0,pointerEvents='none'}
 h.thoughtPool={};return h.thoughtLayer
end
function T.Update(s,poses)
 local h=s.hud;if not h or not h.game or not h.thoughtLayer then return end
 local candidates={};local w=s.native.authority;local width,height=require('game.Style').Size()
 if not h.modal then
  for id,p in pairs(poses)do if p.inView and p.visible~=false and p.mode~='dine'then
   local u=w.units[id];local kind=T.Kind(w,u)
   if kind then
    local at=p.position;local q=s.camera:WorldToScreenPoint(Vector3(at[1],at[2]+1.85,at[3]))
    local x,y=q.x*width+3,q.y*height-38
    if x>=2 and x+44<width and y>=52 and y+41<height-66 then candidates[#candidates+1]={id=id,kind=kind,x=x,y=y,priority=kind=='bread'and 0 or 1,condition=u.condition or 2700}end
   end
  end end
 end
 table.sort(candidates,function(a,b)if a.priority~=b.priority then return a.priority<b.priority end;if a.condition~=b.condition then return a.condition<b.condition end;return a.id<b.id end)
 local used,placed=0,{}
 for _,c in ipairs(candidates)do
  local overlaps=false;for _,old in ipairs(placed)do if math.abs(old.x-c.x)<34 and math.abs(old.y-c.y)<30 then overlaps=true;break end end
  if not overlaps and used<32 then
   used=used+1;placed[#placed+1]=c
   local item=h.thoughtPool[used];if not item then item=bubble(h.thoughtLayer,used);h.thoughtPool[used]=item end
   if item.kind~=c.kind then item.icon:SetStyle({backgroundImage=Art.icons[c.kind]});item.kind=c.kind end
   local x,y=math.floor(c.x+.5),math.floor(c.y+.5)
   if item.x~=x or item.y~=y then item.root:SetStyle({left=x,top=y});item.x,item.y=x,y end
   if not item.visible then item.root:SetVisible(true);item.visible=true end;item.unitId=c.id
  end
 end
 for i=used+1,#h.thoughtPool do local item=h.thoughtPool[i];if item.visible then item.root:SetVisible(false);item.visible=false end;item.unitId=nil end
 h.visibleThoughts=placed
end
return T
