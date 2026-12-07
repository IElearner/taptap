-- SPDX-License-Identifier: AGPL-3.0-only
-- Repair an annexed civilian's later military role being treated as an enemy
-- stationary guard. Preserve historical affiliation and all combat values.
local M={}
function M.Adapt(original)
 assert(type(original)=='string','combat source text required')
 local count=0
 local adapted=original:gsub('%(not u%.campId or u%.raidId or distance',function()count=count+1;return "(team(u)=='player'or not u.campId or u.raidId or distance"end)
 assert(count==4,'unexpected original camp target predicates')
 local old='if u.campId and not u.raidId and distance(u,{x=u.guardX,y=u.guardY})>12 then'
 local _,sites=adapted:gsub(old:gsub('([^%w])','%%%1'),'');assert(sites==1,'unexpected original guard return predicate')
 adapted=adapted:gsub(old:gsub('([^%w])','%%%1'),"if team(u)~='player'and u.campId and not u.raidId and distance(u,{x=u.guardX,y=u.guardY})>12 then")
 return adapted,{changedPredicates=5,originalBytes=#original,adaptedBytes=#adapted,rulesOrCombatValuesChanged=false,affiliationFieldsChanged=false,enemyGuardBranchUnchanged=true}
end
function M.InstallSource(original,label)
 assert(package.loaded['sim.Combat']==nil,'install before loading sim.Combat')
 local adapted,report=M.Adapt(original)
 -- Installing a loader retains the original module API and every other byte.
 package.preload['sim.Combat']=assert(load(adapted,'@'..(label or 'sim/Combat.lua')..':annexed-player-guard-repair'))
 return report
end
function M.Install(sourceFile)
 local f=assert(io.open(sourceFile,'rb'));local original=f:read('*a');f:close()
 return M.InstallSource(original,sourceFile)
end
return M
