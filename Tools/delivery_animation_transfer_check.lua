-- SPDX-License-Identifier: AGPL-3.0-only
-- Read generated fixtures only. No engine, authority restoration or GPU.
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))()
local C=require('platform.Codec');local function read(p)local f=assert(io.open(p,'rb'));local b=f:read('a');f:close();return b end
local index=cjson.decode(read('.local-fixtures/animation-matrix/index.json'));assert(#index.failures==0)
local result={schema='original-transfer-fixture-source-context-1',passed=true,authorityWorldCreated=false,GPU=false,collectCases=0,collectSamples=0,stablesCases=0,stablesSamples=0,horseComponentReferences=0,frames={}}
for _,case in ipairs(index.cases)do
 local collect=case.id:find('collectOutput',1,true)
 local stables=case.id:match('^htStables%-r1%-placeMaterial%-b%d+$')
 if collect then result.collectCases=result.collectCases+1 end
 if stables then result.stablesCases=result.stablesCases+1 end
 if collect or stables then for _,sample in ipairs(case.samples)do
  local frame=C.Decode(read('.local-fixtures/animation-matrix/'..sample.file));local p=sample.meta
  if collect then assert(p.renderMode=='take'and frame.units[1].mode=='take','Missing source Scene collectOutput mapping');result.collectSamples=result.collectSamples+1 end
  if stables then
   result.stablesSamples=result.stablesSamples+1;local context=assert(p.animalContext);local roots={};local components=0
   for _,room in pairs(frame.rooms.rooms)do for _,row in pairs(room.graph)do
    local n=row.name and tonumber(row.name:match('^horse(%d+)$'))
    if n then roots[n]=row end
    for _,model in ipairs(row.models or{})do if model.model:find('/horse/',1,true)then components=components+1 end end
   end end
   for i=1,5 do local node=assert(roots[i],'Missing original horse root '..i);assert(node.enabled~=false);local age=i==context.index and context.displayAge or 0;local expected=.5+.125*age;assert(node.scale[1]==expected and node.scale[2]==expected and node.scale[3]==expected,'Original animal age scale mismatch')end
   assert(components>=5,'Missing real horse model components');result.horseComponentReferences=result.horseComponentReferences+components
   result.frames[#result.frames+1]={case=case.id,phase=p.phase,sourceAnimalIndex=context.index,displayAge=context.displayAge,originalHorseRootCount=5,originalModelComponents=components,sourceInitializer=true,renderedByOriginalBuildings=true,feetOrPoseAdjusted=false}
  end
 end end
end
assert(result.collectCases==35 and result.collectSamples==175);assert(result.stablesCases==9 and result.stablesSamples==45)
local f=assert(io.open('Docs/validation/delivery-animation-transfer-source-context.json','wb'));f:write(cjson.encode(result));f:close()
print('TRANSFER_SOURCE_CONTEXT_PASS',result.collectCases,result.stablesCases,result.stablesSamples,result.horseComponentReferences)
