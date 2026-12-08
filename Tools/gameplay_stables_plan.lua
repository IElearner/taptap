-- Read-only private planning of a legal stables QA continuation.
local legacy,reference,input=arg[1],arg[2],arg[3];package.path=legacy..'/scripts/?.lua;'..package.path;cjson=dofile(reference..'/tests/campaign-v1/json.lua')
cache={Exists=function(_,name)local f=io.open(legacy..'/assets/'..name,'rb');if f then f:close();return true end;return false end,GetFile=function(_,name)local f=io.open(legacy..'/assets/'..name,'rb');if not f then return nil end;return{ReadString=function()return f:read('*a')end,Close=function()f:close()end}end}
local C=require('platform.Codec');C.maxPayloadBytes=268435456;local E=dofile(reference..'/tests/mode-difficulty-v1/Evidence.lua');local d=C.Decode(E.read(input));local w=assert(require('sim.Game').Restore(d.world));require('scheme1.NativeGeometry').Bind(w)
local D=require('data.Definitions');local F=require('scheme1.NativeFlow');local N=require('sim.Navigation');local S=require('sim.Settlements');

local function safe(v)if type(v)~='table'then return v end;local t={};for k,x in pairs(v)do t[tostring(k)]=safe(x)end;return t end
local out={tick=w.tick,definitions={house=D.houses.htStables,worker=D.units.utAnimalBreeder},buildings={},roles={},placements={}}
for _,u in pairs(w.units)do if u.alive and(u.team or'player')=='player'then out.roles[u.type]=(out.roles[u.type]or 0)+1 end end
for _,b in pairs(w.buildings)do if(b.team or'player')=='player'and b.state=='complete'then out.buildings[#out.buildings+1]={id=b.id,type=b.type,x=b.x,y=b.y,settlementId=b.settlementId,inventory=b.inventory,queue=b.queue,workerId=b.workerId}end end
table.sort(out.buildings,function(a,b)return a.id<b.id end)
for y=5,42 do for x=5,42 do local ok,why=F.CanPlanVisual(w,'htStables',x,y);if ok then out.placements[#out.placements+1]={x=x,y=y}end end end
local Roads=dofile(reference..'/tests/conquest-normal-v5/Roads.lua');out.legalPublicCommands=assert(Roads.Building(w,N.Entrance(w,w.buildings[1]),'htStables',20,13),'no reachable legal stables plot');out.legalPublicCommands[#out.legalPublicCommands+1]={kind='queueUnit',buildingId=2,unitType='utAnimalBreeder'};print(cjson.encode(safe(out)))
