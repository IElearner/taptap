-- SPDX-License-Identifier: AGPL-3.0-only
-- Exercise the original Persistence.Write/Read using an in-memory test file host.
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))()
FILE_READ=1;FILE_WRITE=2
local files={}
fileSystem={FileExists=function(_,path)return files[path]~=nil end}
File=function(path,mode)
 local opened=mode==FILE_WRITE or files[path]~=nil
 return {IsOpen=function()return opened end,ReadString=function()return files[path]end,
  WriteString=function(_,value)files[path]=value end,Flush=function()end,Close=function()opened=false end}
end
local Native=require('scheme1.NativeSession')
local Game=require('sim.Game')
local Codec=require('platform.Codec')
local Persistence=require('game.Persistence')
local a=Native.New{mode='peace',difficulty='normal',seed=17}
for i=1,100 do assert(Native.Step(a))end
assert(Persistence.Write(a,'quick'))
local b,why=Persistence.Read('quick');assert(b,why)
for i=1,100 do assert(Native.Step(a));assert(Native.Step(b))end
local snapshot={world=Game.Snapshot(b.authority),actors=b.actors,cargo=b.cargo}
local path='.local-fixtures/formal-native-peace-seed17-restored-tick200.exact2.json'
local file=assert(io.open(path,'wb'));file:write(Codec.Encode(snapshot,7));file:close()
print('Original Persistence.Write/Read oracle prepared; uninterrupted navigationRevision='..a.authority.navigationRevision..', restored='..b.authority.navigationRevision)
