-- SPDX-License-Identifier: AGPL-3.0-only
-- Runs against the untouched frozen Lua source; writes only synthetic/local evidence.
local legacy, source, output = assert(arg[1]), assert(arg[2]), assert(arg[3])
package.path = legacy .. '/scripts/?.lua;' .. package.path
cjson = dofile(source .. '/tests/campaign-v1/json.lua')
local Codec = require('platform.Codec')
local Game = require('sim.Game')
local function read(path) local f=assert(io.open(path,'rb'));local s=f:read('*a');f:close();return s end
local function write(path, text) local f=assert(io.open(path,'wb'));assert(f:write(text));assert(f:close()) end
if arg[4]=='verify-csharp' then
 for _,case in ipairs(cjson.decode(read(output..'/oracle-cases.json')).cases)do
  local restored=Codec.Decode(read(output..'/csharp-roundtrip/'..case.name..'.json'))
  assert(Codec.Exact(Codec.Decode(read(output..'/'..case.compactPath)),restored),'C# differs from Lua: '..case.name)
 end
 print('PASS Lua independently decoded all C# saves with exact types, keys and double bits')
 return
end
local edge = {
 [1]='numeric-key', ['1']='string-key', empty={}, flag=false,
 min=math.mininteger, max=math.maxinteger, exactLarge=9007199254740993,
 negativeZero=-0.0, floatOne=1.0, integerOne=1, tiny=5e-324,
 text='中文\nquote" slash\\ emoji😀', ['😀']='supplementary', ['\u{e000}']='BMP',
 nested={[2]={value=.1},[9]={value=-.25}},
}
local cases = {}
local function add(name, value, compactOnly)
 local row={name=name,compactPath=name..'.exact2.json'}
 write(output..'/'..row.compactPath,Codec.Encode(value,7))
 if not compactOnly then
  row.legacyPath=name..'.exact1.json';write(output..'/'..row.legacyPath,Codec.EncodeLegacy(value,7))
 end
 cases[#cases+1]=row
end
add('edge-values',edge)
add('empty-table',{})
add('scalar-string','i123 is text')
local opening=Game.New({mode='peace',difficulty='normal',seed=17})
assert(Game.Check(opening));add('formal-peace-seed17-tick0',Game.Snapshot(opening))
for _=1,100 do assert(Game.Step(opening))end
assert(Game.Check(opening));add('formal-peace-seed17-tick100',Game.Snapshot(opening))
cache={
 Exists=function(_,name)local f=io.open(legacy..'/assets/'..name,'rb');if f then f:close();return true end;return false end,
 GetFile=function(_,name)
  local f=io.open(legacy..'/assets/'..name,'rb');if not f then return nil end
  return{ReadString=function()return f:read('*a')end,Close=function()f:close()end}
 end
}
local Native=require('scheme1.NativeSession')
local session=Native.New({mode='peace',difficulty='normal',seed=17})
local function nativeSnapshot(s)return{world=Game.Snapshot(s.authority),actors=Codec.Clone(s.actors),cargo=Codec.Clone(s.cargo)}end
assert(Native.Check(session));add('formal-native-peace-seed17-tick0',nativeSnapshot(session))
for _=1,100 do assert(Native.Step(session))end
assert(Native.Check(session));add('formal-native-peace-seed17-tick100',nativeSnapshot(session))
Native.Close(session)
local raw=read(legacy..'/assets/saves/peace-population-300.json')
local town=Codec.Decode(raw)
-- The source's old exact-1 encoding of this town exceeds its own 64 MiB decoder cap.
add('peace-population-300',town,true)
local frames={};local accumulator,steps=0,0
for i=1,7200 do
 local dt=({1/60,.02,.2,.35,0,.005})[(i-1)%6+1]
 local speed=i<=3600 and 2 or 4
 accumulator=accumulator+math.min(dt,.2)*speed
 while accumulator>=.2 do steps=steps+1;accumulator=accumulator-.2 end
 frames[#frames+1]={dt=dt,displaySpeed=speed/2,steps=steps}
end
write(output..'/oracle-cases.json',cjson.encode({cases=cases,clockFrames=frames}))
print('Prepared '..#cases..' Lua oracle cases and '..#frames..' clock checkpoints')
