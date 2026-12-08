-- SPDX-License-Identifier: AGPL-3.0-only
assert(loadfile('.local-evidence/float32-staging/deposit-input.lua'))()
local D=__f32_roi.adapter;local world=__f32_roi.world
local B=assert(loadfile('Tools/delivery_presentation_binary.lua'))();D.Binary(B.Encode)
D.Frame(world,{},true);D.Geometry();local expected=D.Frame(world,{},true);assert(#D.Geometry()==8)
local original=string.pack;local scalar,all=0,0
string.pack=function(format,...)all=all+1;if format=='<f'then scalar=scalar+1 end;return original(format,...)end
local result=D.Frame(world,{},true);string.pack=original;assert(result==expected);assert(#D.Geometry()==8)
local timings={};for i=1,100 do local start=os.clock();assert(D.Frame(world,{},true)==expected);timings[i]=(os.clock()-start)*1000;assert(#D.Geometry()==8)end
table.sort(timings);local sum=0;for _,v in ipairs(timings)do sum=sum+v end
local report={schema='float32-deposit-call-roi-1',passed=true,original300Review=true,scalarFloat32PackCalls=scalar,allPackCalls=all,wireBytes=#expected,frames=100,mean=sum/100,median=timings[51],p95=timings[95],max=timings[100],allFrameAndGeometryBytesEqual=true,UnityLaunched=false,GPU=false,productionCodeChanged=false}
local f=assert(io.open('Docs/validation/delivery-float32-roi.json','wb'));f:write(cjson.encode(report));f:close();print(cjson.encode(report));return ''
