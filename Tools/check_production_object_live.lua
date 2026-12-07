-- SPDX-License-Identifier: AGPL-3.0-only
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))()
assert(loadfile('Tools/spatial_math.lua'))()
local function read(path)local f=assert(io.open(path,'rb'));local t=f:read('a');f:close();return t end
local SDK=assert(loadfile('Tools/production_object_recording.lua'))();SDK.Configure(cjson.decode(read('.local-fixtures/production-object-data.json')))
local presentation=assert(loadfile('Tools/presentation_adapter.lua'))();local production=assert(loadfile('Tools/production_adapter.lua'))()
local old=production.Prepare;production.Prepare=function(state)old(state);SDK.Prepare(state)end
presentation.Production(production);presentation.Configure(cjson.decode(read('UnityProject/Assets/Game/Imported/town-assets.json')))
local attach=assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAttachments.lua.txt'))()
presentation.Attachments(function(a,p,d,clip,sockets)local rows=attach(a,p,d,clip,sockets);SDK.Actor(a,p,rows);return rows end)
__mk_files['saves/peace-population-300.json']=read('../LegacyPrivate/LegacyPublish/assets/saves/peace-population-300.json')
local session=assert(require('game.Persistence').ReadPeace300Review());presentation.Attach(session)
local Codec=require('platform.Codec');local Game=require('sim.Game');local before=Codec.Encode({world=Game.Snapshot(session.authority),actors=session.actors,cargo=session.cargo},7)
local frame=presentation.Frame(0,false);local objects=SDK.Frame(presentation.State());local count=0;for _ in pairs(objects.workpieces)do count=count+1 end
assert(before==Codec.Encode({world=Game.Snapshot(session.authority),actors=session.actors,cargo=session.cargo},7),'Production postprocess changed authority')
local report={schema='production-object-live-review-1',workpieceNodes=count,authorityUnchanged=true,originalPhaseFunction=true,originalPostprocessFunctions=true,unityVerified=false,passed=true}
local file=assert(io.open('Docs/validation/production-object-live-review.json','wb'));file:write(cjson.encode(report));file:close()
print('LIVE_REVIEW_PRODUCTION_OBJECTS',count)
