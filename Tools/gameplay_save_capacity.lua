-- SPDX-License-Identifier: AGPL-3.0-only
-- Reproduce NativeSave capacity on an independent diagnostic copy, not a game input.
local legacy,source,path,output=assert(arg[1]),assert(arg[2]),assert(arg[3]),assert(arg[4])
package.path=legacy..'/scripts/?.lua;'..package.path;cjson=dofile(source..'/tests/campaign-v1/json.lua')
cache={Exists=function(_,name)local f=io.open(legacy..'/assets/'..name,'rb');if f then f:close();return true end;return false end,
GetFile=function(_,name)local f=io.open(legacy..'/assets/'..name,'rb');if not f then return nil end;return{ReadString=function()return f:read('*a')end,Close=function()f:close()end}end}
local Codec=require('platform.Codec');local limit=Codec.maxPayloadBytes
local data,reader=dofile(assert(arg[0]:match('^(.*)/[^/]+$'))..'/gameplay_exact_snapshot_reader.lua')(path,Codec)
local w=assert(require('sim.Game').Restore(data.world));local Native=require('scheme1.NativeSession');local session=Native.Attach(w,data.actors,data.cargo)
local valid,errors=Native.Check(session);assert(valid,table.concat(errors,';'))
local files={};FILE_READ='read';FILE_WRITE='write'
File=function(name,mode)
 if arg[5]then
  local f=io.open(arg[5]..'/'..name,mode==FILE_WRITE and'wb'or'rb')
  return{IsOpen=function()return f~=nil end,ReadString=function()return f:read('*a')end,WriteString=function(_,bytes)files[name]=#bytes;return assert(f:write(bytes))end,Flush=function()return assert(f:flush())end,Close=function()if f then return assert(f:close())end end}
 end
 return{IsOpen=function()return mode==FILE_WRITE or files[name]~=nil end,ReadString=function()return files[name]end,WriteString=function(_,bytes)files[name]=bytes end,Flush=function()end,Close=function()end}
end
local Save=require('scheme1.NativeSave');local written,why=Save.Write(session);local restored,readWhy=Save.Read()
local sizes={};for name,bytes in pairs(files)do sizes[#sizes+1]={slot=name,bytes=type(bytes)=='string'and #bytes or bytes}end
assert(Codec.maxPayloadBytes==limit,'original native limit changed')
local report={scope='independent read-only capacity diagnosis of actual formal-run snapshot; never used as authority input',tick=w.tick,nativeCheckPassed=valid,reader=reader,nativeCodecLimitUnchanged=true,nativeSaveWriteSucceeded=written==true,nativeSaveWriteMessage=why,nativeSaveReadSucceeded=restored~=nil,nativeSaveReadMessage=readWhy,physicalWrittenSlots=sizes,originalSizeRefusalReproduced=not reader.nativeDecodeAccepted and written==false and restored==nil}
local f=assert(io.open(output,'wb'));f:write(cjson.encode(report));f:close();print(cjson.encode(report))
