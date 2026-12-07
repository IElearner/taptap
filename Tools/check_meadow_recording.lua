-- SPDX-License-Identifier: AGPL-3.0-only
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))();assert(loadfile('Tools/presentation_adapter.lua'))()
local G=assert(loadfile('Tools/graphics_recording.lua'))();local M=assert(loadfile('Tools/meadow_recording.lua'))()
local function read(p)local f=assert(io.open(p,'rb'));local text=f:read('a');f:close();return text end
local function write(p,text)local f=assert(io.open(p,'wb'));f:write(text);f:close()end
M.Configure(cjson.decode(read('.local-fixtures/meadow-data.json')))
local N=require('scheme1.NativeSession');local Game=require('sim.Game');local Codec=require('platform.Codec');local W=require('scheme1.World')
local n=N.New{mode='peace',difficulty='normal',seed=17};local w=n.view
G.Terrain(w);G.Instances(w)
-- Test-only introspection until Root adds the public read-only getter. No mutation.
local function foliage()
 if G.FoliageEnvironment then return G.FoliageEnvironment(w)end
 for i=1,50 do local name,value=debug.getupvalue(G.Instances,i);if name=='foliage'then return value.state end;if not name then break end end
 error('Original foliage state unavailable')
end
local e=foliage();local b;for _,value in pairs(w.buildings)do if value.type=='htInn'then b=value;break end end;b=b or next(w.buildings)and select(2,next(w.buildings));assert(b)
local x,z=W.Center(b);local s={world=w,focusX=x,focusZ=z,span=14,daylight=1,options={quality='high'},cameraMoving=true}
local before=Codec.Encode({world=Game.Snapshot(n.authority),actors=n.actors,cargo=n.cargo},7)
local function frame()return M.Frame(s,G.Environment(w),e,G)end
local moving=frame();assert(moving.audit.tuftChunks==0 and moving.audit.river.chunks==0 and#M.Geometry()==8,'Drag created initial meadow chunks')
s.cameraMoving=false;local priorTuft,priorBuilds=0,0;local last
for i=1,16 do
 local f=frame();local a=f.audit
 assert(a.tuftChunks-priorTuft<=1,'Source tuft one-chunk budget lost')
 assert(a.river.builds-priorBuilds<=1,'Source river one-chunk budget lost')
 assert(a.tuftChunks<=9 and a.river.chunks<=9,'Original 9-ring exceeded')
 priorTuft,priorBuilds=a.tuftChunks,a.river.builds;last=f
end
assert(last.audit.tuftChunks==9 and last.audit.river.chunks==9,'Actual formal focus did not populate original ring')
assert(last.audit.stands+last.audit.ribbons>0 and last.audit.river.vertices>0,'Original decorators produced no visible geometry')
local warm=M.Geometry();assert(#warm>8 and string.unpack('<I4',warm,5)>=18,'Entry warming lost unconsumed original chunks');frame();assert(#M.Geometry()==8,'Stable original meadow geometry should have an empty delta')
local initial=last.audit
s.cameraMoving=true;s.focusX=s.focusX+36;s.focusZ=s.focusZ+36;local drag=frame();assert(drag.audit.river.builds==priorBuilds and drag.audit.tuftChunks==priorTuft,'Drag rebuilt original decoration')
s.cameraMoving=false;s.focusX=x;s.focusZ=z
s.span=48;local faded=frame();assert(faded.audit.fade>0 and faded.audit.fade<1,'Original Q fade band not applied')
assert(faded.materials['scheme1/environment/MeadowTufts.xml'].parameters.distance_fade==require('scheme1.VisualQuality').GrassFade(s))
s.span=70;local far=frame();assert(far.audit.tuftChunks==0,'Source far zoom must destroy tuft chunks');local disabled=M.Geometry();assert(#disabled>8,'Far zoom must publish disabled geometry')
s.span=14;local near
for i=1,12 do near=frame()end;assert(near.audit.tuftChunks==9 and near.audit.river.chunks==9)
s.daylight=.2;local light=frame();local params=light.materials['scheme1/environment/MeadowTufts.xml'].parameters;assert(math.abs(params.grass_light[1]-(.12+.90*.2))<.00001,'Original daylight uniform lost')
M.Reset();frame();local rebuilt=M.Geometry();assert(#rebuilt>8,'Same-world renderer replacement must republish all surviving geometry');frame();assert(#M.Geometry()==8,'Publication reset did not resume deltas')
assert(before==Codec.Encode({world=Game.Snapshot(n.authority),actors=n.actors,cargo=n.cargo},7),'Decoration changed authoritative state')
write('.local-fixtures/formal-meadow-seed17.mkg',rebuilt)
local report={schema='merchant-knights-original-meadow-1',passed=true,formal=initial,sourceModules={'MeadowTufts.Update','RiverMeadow.Update','ViewResources.Pump'},maxOneChunkPerSettledFramePerModule=true,dragBuildsNone=true,sourceNineRing=true,entryWarmingRetainsUnconsumedChunks=true,sourceQFade=true,sourceDaylightUniform=true,sourceFarAndNearReturn=true,sameWorldRendererRebuild=true,authorityUnchanged=true,geometryBytes=#rebuilt,Unity=false,GPU=false}
write('Docs/validation/delivery-meadow-recording.json',cjson.encode(report));print('Original meadow PASS:',initial.tuftChunks,'tuft chunks,',initial.river.chunks,'river chunks,',initial.river.vertices,'authored vertices;',initial.stands,'stands,',initial.ribbons,'roadside ribbons; authority unchanged')
