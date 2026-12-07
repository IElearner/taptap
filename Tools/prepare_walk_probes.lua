-- SPDX-License-Identifier: AGPL-3.0-only
-- Isolated animation inputs; never alter a saved game or authoritative world.
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))()
local presentation=assert(loadfile('Tools/presentation_adapter.lua'))()
local file=assert(io.open('UnityProject/Assets/Game/Imported/town-assets.json','rb'));presentation.Configure(cjson.decode(file:read('*a')));file:close()
assert(loadfile('Tools/spatial_math.lua'))()
presentation.Attachments(assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAttachments.lua.txt'))())
local animate
for i=1,100 do local name,value=debug.getupvalue(presentation.Frame,i);if name=='animate'then animate=value;break end end
assert(animate,'Frozen presentation function changed')
local Skin=require('scheme1.SkinnedActors');local probes={}
for case,config in ipairs({{label='serf-empty',role='utSerf'},{label='serf-brine',role='utSerf',carry='wtBrine'},{label='builder-empty',role='utBuilder'},{label='builder-tool',role='utBuilder',tool=true}})do
 local samples={};local stride
 for step=0,7 do
  local phase=step/8
  local pose={mode='walk',position={0,0,0},direction='S',time=phase,walkPhase=phase,visible=true,carry=config.carry}
  if config.tool then pose.tools={{prop='shovel'}};pose.toolsHeld={true}end
  stride=assert(Skin.WalkStride(Skin.Definition(config.role),pose));pose.distance=phase*stride
  local row={role=config.role,mode=pose.mode,position=pose.position,direction=pose.direction,distance=pose.distance,walkPhase=phase,animation=animate(-case,config.role,pose)}
  -- Keep each phase independent of the recorder's mutable controller tables.
  samples[#samples+1]=require('platform.Codec').Decode(require('platform.Codec').Encode(row,1))
 end
 probes[#probes+1]={label=config.label,stride=stride,samples=samples}
 print(config.label,'stride',stride,'clip',samples[1].animation.clip,'layers',#samples[1].animation.layers)
end
file=assert(io.open('.local-fixtures/walk-probes.exact2.json','wb'));file:write(require('platform.Codec').Encode(probes,1));file:close()
