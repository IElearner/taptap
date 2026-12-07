local Codec=require('platform.Codec')
local S={}
local function path(name,index)return'river-valley-v1-'..name..'-'..index..'.json'end
local function read(name,index)
 if not File then return nil,'missing'end
 if fileSystem and not fileSystem:FileExists(path(name,index))then return nil,'missing'end
 local f=File(path(name,index),FILE_READ)
 if not f or not f:IsOpen()then return nil,'missing'end
 local bytes=f:ReadString();f:Close()
 local ok,value,generation=pcall(Codec.Decode,bytes)
 if not ok or type(value)~='table'then return nil,'invalid'end
 return{value=value,generation=generation},nil
end
function S.Read(name)
 assert(type(name)=='string'and name:match('^[%w%-]+$'),'invalid storage name')
 local a,ea=read(name,1);local b,eb=read(name,2)
 if a and(not b or a.generation>=b.generation)then return a.value,a.generation,2 end
 if b then return b.value,b.generation,1 end
 return nil,0,1,ea=='missing'and eb=='missing'and'missing'or'invalid'
end
function S.Write(name,value)
 local _,generation,index,why=S.Read(name)
 if why=='invalid'then return false,'存档损坏，原文件已保留。'end
 local ok,bytes=pcall(Codec.Encode,value,generation+1)
 if not ok then return false,'无法整理存档。'end
 local f=File(path(name,index),FILE_WRITE)
 if not f or not f:IsOpen()then return false,'无法写入存档。'end
 f:WriteString(bytes);f:Flush();f:Close()
 local verified=read(name,index)
 if not verified or verified.generation~=generation+1 then return false,'存档校验失败，上一份进度已保留。'end
 return true
end
return S
