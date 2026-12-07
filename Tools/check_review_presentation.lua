-- SPDX-License-Identifier: AGPL-3.0-only
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))()
local Native=require('scheme1.NativeSession')
local file=assert(io.open('../LegacyPrivate/LegacyPublish/assets/saves/peace-population-300.json','rb'));__mk_files['saves/peace-population-300.json']=file:read('*a');file:close()
local session,why=require('game.Persistence').ReadPeace300Review();assert(session,why)
local function json(path)local f=assert(io.open(path,'rb'));local data=cjson.decode(f:read('*a'));f:close();return data end
local catalog=json('UnityProject/Assets/Game/Imported/town-assets.json')
local presentation=assert(loadfile('Tools/presentation_adapter.lua'))();presentation.Configure(catalog);presentation.Attach(session)
local frame=require('platform.Codec').Decode(presentation.Frame(0,false));local count=0
local models={};for _,row in ipairs(catalog.actors)do models[row.model]=true end;for _,row in ipairs(catalog.alternateActors)do models[row.model]=true end
local animations={};for _,row in ipairs(catalog.files)do animations[row.legacyPath]=true end
for _,unit in pairs(frame.units)do
 count=count+1;assert(models[unit.animation.model],unit.animation.model)
 for _,layer in ipairs(unit.animation.layers)do assert(animations[layer.file],'Unstaged current animation: '..layer.file)end
end
local buildings=0;for _ in pairs(frame.buildings)do buildings=buildings+1 end
assert(count==300 and buildings==118);assert(session.bundledReview)
print('Original 300-person presentation selection PASS:',count,'people,',buildings,'buildings, tick',frame.tick)

local graphics=assert(loadfile('Tools/graphics_recording.lua'))()
local instances=require('platform.Codec').Decode(graphics.Instances(session.view));local total,kinds=0,{}
for _,row in pairs(instances.instances)do total=total+1;kinds[row.kind]=(kinds[row.kind]or 0)+1 end
local okay,errors=Native.Check(session);assert(okay,table.concat(errors,'; '))
print('Original environment selections:',total,cjson.encode(kinds))
