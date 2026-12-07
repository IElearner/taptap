-- SPDX-License-Identifier: AGPL-3.0-only
-- Enumerate current source bindings through original dynamic actor selection.
-- No filesystem glob, historical bank scan, actor pose or world mutation.
local M={}
function M.Collect(Skin,stations,library)
 local C=require('reborn.Catalog');local Motion=require('scheme1.ProductionMotion');local W=require('scheme1.World');local Stations=require('scheme1.CastStations')
 local out={schema='original-dynamic-actor-contexts-1',definitions={},contexts={},shadowedBenchRows={}};local selected={}
 local function context(base,role,kind,label,p,expected)
  p.buildingKind=kind;local actual=assert(Skin.InteractionDefinition(base,p));local changed=actual~=base;local definition
  if changed then
   definition=selected[actual]
   if not definition then definition=#out.definitions+1;selected[actual]=definition;out.definitions[definition]={key='@interaction:'..kind..':'..definition,role=role,buildingKind=kind,definition=actual,selectionPose={mode=p.mode,buildingKind=kind,carry=p.carry,transferSlot=p.transferSlot and{}or nil,dineProgress=p.dineProgress,dineInterior=p.dineInterior}}end
  end
  local chosen=Motion.Choose(actual,p)
  if expected then assert(chosen==expected,'Original dynamic selection differs '..kind..'/'..label..': '..tostring(chosen)..' vs '..expected)end
  local clip=chosen and assert(actual.clips[chosen]);local file=clip and(clip.file or(actual.animationRoot or actual.model:match('^(.*/)'))..chosen..'.ani')
  out.contexts[#out.contexts+1]={building=kind,role=role,context=label,mode=p.mode,recipe=p.recipeIndex,ware=p.carry or p.transferSlot and p.transferSlot.ware,group=p.transferSlot and p.transferSlot.group or p.cargoVisual and p.cargoVisual.group,index=p.transferSlot and p.transferSlot.index or p.cargoVisual and p.cargoVisual.index,selectedClip=chosen,file=file,model=actual.model,definition=definition,dynamicDefinition=changed,source='Original Skinned.InteractionDefinition + ProductionMotion.Choose/Bench/SlotClip/CarryClip'}
 end
 local function bindings(base,role,kind,key,recipeIndex,recipe,bank,source,isCarry)
  local slots=source and(source[key]or source)or{};local found={}
  local function each(group,index,row)
   local token=group..'/'..index;if found[token]then return end;found[token]=true
   local wares=C.Keys(group=='input'and recipe.inputs or recipe.outputs)
   for _,ware in ipairs(wares)do for _,mode in ipairs(isCarry and{'walk','idle'}or{'take','put'})do
    local p={mode=mode,recipeIndex=recipeIndex,carry=isCarry and ware or nil};local slot={group=group,index=index,sourceRecipe=key,sourceKind=kind,ware=ware}
    if isCarry then p.cargoVisual=slot else p.transferSlot=slot end
    context(base,role,kind,(isCarry and'carry/'or'slot/')..key..'/'..token..'/'..ware..'/'..mode,p)
    if not isCarry and mode=='put'and type(row)=='table'then for bench in pairs(row.putFromBench or{})do p.transferSourceVisual={group='bench',index=tonumber(bench),sourceRecipe=key};context(base,role,kind,'slot-from-bench/'..key..'/'..token..'/'..ware..'/'..bench,p)end end
   end end
  end
  for _,group in ipairs({'input','output','bench'})do
   for index,row in pairs(type(slots[group])=='table'and slots[group]or{})do if tonumber(index)then each(group,tonumber(index),row)end end
  end
  for name,row in pairs(slots)do if type(name)=='string'then local group,index=name:match('^(input)_(%d+)$');if not group then group,index=name:match('^(output)_(%d+)$')end;if not group then group,index=name:match('^(bench)_(%d+)$')end;if group then each(group,tonumber(index),row)end end end
 end
 for _,kind in ipairs(C.Keys(stations.buildings))do local profile=stations.buildings[kind];local role=profile.role
  if role and C.buildings[kind]then
   local base=assert(Skin.Definition(role,kind));context(base,role,kind,'default-idle',{mode='idle'})
   -- Actual special branches of InteractionDefinition, without claiming an
   -- isolated dining context is a formal live seat/simulation fixture.
   context(base,role,kind,'dining-definition',{mode='dine',dineProgress=1})
   local bank=Motion.InteractionBank(kind)
   for recipeIndex,recipe in ipairs(C.buildings[kind].recipes or{})do
    local model=W.Definition{type=kind,recipeIndex=recipeIndex};local station=Stations.Station(kind,recipe);local key=Stations.Key(kind,station)
    context(base,role,kind,'work/'..key,{mode='work',stationProfile=station,recipeIndex=recipeIndex})
    if bank then
     local all=bank.benchBindings and(bank.benchBindings[key]or bank.benchBindings)or{}
     for _,mode in ipairs({'placeMaterial','collectOutput'})do for index,row in ipairs(all[mode]or{})do
      local live=Motion.Bench(kind,key,mode,row.ware,row.ordinal,row.animalIndex,row.animalAge)
      if live and live.clip==row.clip then
       local slot={};for k,v in pairs(live)do slot[k]=v end;slot.group='bench';slot.index=row.ordinal or 1;slot.sourceRecipe=key;slot.sourceKind=kind
       -- Scene maps the native collectOutput floor action to pose.mode=take.
       local p={mode=mode=='collectOutput'and'take'or mode,recipeIndex=recipeIndex,transferSlot=slot,benchTransfer=true,stationProfile=station}
       context(base,role,kind,'bench/'..key..'/'..mode..'/'..index,p,row.clip)
       p.carry=row.ware;context(base,role,kind,'bench-held/'..key..'/'..mode..'/'..index,p,row.clip)
       if mode=='placeMaterial'then for sourceIndex,file in pairs(row.placeFromInput or{})do p.transferSourceVisual={group='input',index=tonumber(sourceIndex),sourceRecipe=key};context(base,role,kind,'bench-from-input/'..key..'/'..index..'/'..sourceIndex,p,file)end end
      else out.shadowedBenchRows[#out.shadowedBenchRows+1]={building=kind,recipe=key,mode=mode,index=index,clip=row.clip,reason='Original Bench selects a different current more-specific binding'}end
     end end
     bindings(base,role,kind,key,recipeIndex,recipe,bank,bank.slotBindings,false)
     bindings(base,role,kind,key,recipeIndex,recipe,bank,bank.carryBindings,true)
    end
   end
  end
 end
 return out
end
return M
