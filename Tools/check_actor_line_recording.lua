-- SPDX-License-Identifier: AGPL-3.0-only
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))()
assert(loadfile('Tools/presentation_adapter.lua'))();assert(loadfile('Tools/spatial_math.lua'))()
local function read(path)local f=assert(io.open(path,'rb'));local b=f:read('a');f:close();return b end
local SDK=assert(loadfile('Tools/production_object_recording.lua'))();SDK.Configure(cjson.decode(read('.local-fixtures/production-object-data.json')))
local M=assert(loadfile('Tools/actor_line_recording.lua'))();M.Configure(SDK)
local Skin=require('scheme1.SkinnedActors');local A=require('scheme1.Assets')
local function xyz(p)return{p.x,p.y,p.z}end
local function frame(prop,p)return{prop=prop,position=p,rotationXYZW={0,0,0,1},scale={1,1,1},enabled=true}end
local function near(a,b)assert(math.abs(a-b)<.00001,tostring(a)..' ~= '..b)end
local bow=SDK.CreateProp('bow');local d=assert(Skin.Definition('utBowman'));local key
for i,weapon in ipairs(d.equipment)do if weapon.prop=='bow'then key='weapon'..i end end;assert(key)
local actor={definition=d,pose={mode='train'},mode='train',visible=true,objectAttachmentNodes={[key]=bow}}
local frames={['1']={attachments={[key]=frame('bow',{2,3,4})},ToolSocketR={position={2.1,3.2,4.3},rotationXYZW={0,0,0,1}}}}
local result=M.Frame({[1]=actor},frames,nil)
local body=assert(bow:GetComponent('StaticModel'));assert(body.model.name==(A.PropDefinition('bow').equipmentBody or{}).model)
local cords={};for _,row in pairs(result.extras['1'].graph)do if row.name=='BowString1'or row.name=='BowString2'then cords[#cords+1]=row;assert(row.enabled);assert(row.models[1].model=='Models/Box.mdl');assert(not row.models[1].castShadows)end end;assert(#cords==2)
local spec=A.PropDefinition('bow').equipmentBody;local ends=spec.stringEnds
for _,row in ipairs(cords)do local i=tonumber(row.name:sub(-1));local tip=Vector3(2,3,4)+A.V(ends[i]);local knot=Vector3(2.1,3.2,4.3);local midpoint=(tip+knot)*.5
 near(row.position[1],midpoint.x);near(row.position[2],midpoint.y);near(row.position[3],midpoint.z);near(row.scale[3],(tip-knot).length)
end
actor.mode='idle';actor.pose.mode='idle';local relaxed=M.Frame({[1]=actor},frames,nil)
local changed=false;for k,row in pairs(relaxed.extras['1'].graph)do local prior=result.extras['1'].graph[k];if row.name=='BowString1'and row.scale[3]~=prior.scale[3]then changed=true end end;assert(changed,'Original idle bow must relax to midpoint')
M.Reset()
local rod=SDK.CreateProp('fishingrod');local draw=assert(rod:GetComponent('StaticModel'));local original=draw.model
local fisher={definition=assert(Skin.Definition('utFisher')),pose={mode='work',outdoorWork=true,outdoorPlan={action='fish',sourceId=1,contact={4,.25,7}}},mode='work',visible=true,objectAttachmentNodes={tool1=rod}}
local final={['2']={attachments={tool1=frame('fishingrod',{2,3,4})}}}
local fish=M.Frame({[2]=fisher},final,.7)
assert(draw.model.name=='fishing-line-v1/Rod.mdl')
local line,float
for _,row in pairs(fish.extras['2'].graph)do if row.name=='FishingLine'then line=row elseif row.name=='FishingFloat'then float=row end end
assert(line and float and line.enabled and float.enabled)
near(float.position[1],4);near(float.position[2],.7);near(float.position[3],7)
near(float.scale[1],8.5);near(float.scale[2],2.5);near(float.scale[3],2.5)
local start=Vector3(2,3,4)+Vector3(0,.0788,.8468);local top=Vector3(4,.731,7)
near(line.position[1],(start.x+top.x)/2);near(line.position[2],(start.y+top.y)/2);near(line.scale[2],(top-start).length)
fisher.pose.outdoorPlan=nil;local stopped=M.Frame({[2]=fisher},final,.7);assert(draw.model==original)
for _,row in pairs(stopped.extras['2'].graph)do if row.name=='FishingLine'or row.name=='FishingFloat'then assert(not row.enabled)end end
fisher.pose.outdoorPlan={action='fish',sourceId=1,contact={4,.25,7}};M.Frame({[2]=fisher},final,.7);assert(draw.model~=original)
local removed=M.Frame({[2]=fisher},{},.7);assert(draw.model==original and next(removed.extras)==nil and removed.attachments['2'].tool1)
-- The setup fragment is verbatim frozen code; final line decisions use Skin.Attach directly.
local source=read('../LegacyPrivate/LegacyPublish/scripts/scheme1/SkinnedActors.lua');local code=read('Tools/actor_line_recording.lua')
local a=assert(source:find("                if weapon.prop=='bow' and not a.bowString then",1,true));local b=assert(source:find('\n            end\n        end',a,true))
local at=assert(code:find('-- BEGIN FROZEN bow setup\n',1,true))+#'-- BEGIN FROZEN bow setup\n';local stop=assert(code:find('\n-- END FROZEN bow setup',at,true));assert(code:sub(at,stop-1)==source:sub(a,b-1))
print('Original actor-line recording PASS: isolated actual bow body/draw/relax and fishing rod eye->source cell/water level/float/hide/model restore; original Skinned.Attach + FishingLine.Update; NOT live archery/fishing capture')
