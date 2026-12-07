-- SPDX-License-Identifier: AGPL-3.0-only
-- Internal presentation transport only. Exact save codecs/frozen rules unchanged.
local M={};local pack=string.pack;local kind=math.type;local huge=math.huge
local defaults={maxBytes=64*1024*1024,maxDepth=100,maxNodes=4*1024*1024,maxStringBytes=8*1024*1024,maxPairs=1024*1024}
function M.EncodeLua(value,options)
 local limits={};for name,default in pairs(defaults)do local n=options and options[name]or default;assert(kind(n)=='integer'and n>0 and n<=default,'Invalid presentation binary limit '..name);limits[name]=n end
 assert(limits.maxBytes>=9,'Invalid presentation binary size limit')
 local parts={'MKP1',''};local bytes,nodes=0,0;local active={}
 local function emit(text)bytes=bytes+#text;assert(bytes<=limits.maxBytes-8,'Presentation binary size limit');parts[#parts+1]=text end
 local function text(s)
  assert(#s<=limits.maxStringBytes,'Presentation string size limit');assert(utf8.len(s),'Invalid presentation UTF-8');emit(pack('<BI4',5,#s));emit(s)
 end
 local write
 write=function(v,depth)
  assert(depth<limits.maxDepth,'Presentation binary depth limit');nodes=nodes+1;assert(nodes<=limits.maxNodes,'Presentation binary node limit')
  local t=type(v)
  if t=='nil'then emit('\0')
  elseif t=='boolean'then emit(v and'\2'or'\1')
  elseif t=='number'then
   if kind(v)=='integer'then emit(pack('<Bi8',3,v))else assert(v==v and v~=huge and v~=-huge,'Nonfinite presentation number');emit(pack('<Bd',4,v))end
  elseif t=='string'then text(v)
  elseif t=='table'then
   assert(not active[v],'Cyclic presentation table');active[v]=true
   local keys={};for key in pairs(v)do assert(type(key)=='string'or type(key)=='number'and kind(key)=='integer','Invalid presentation table key');keys[#keys+1]=key;assert(#keys<=limits.maxPairs,'Presentation table pair limit')end
   -- Preserve original Codec traversal: integer keys first, then raw UTF-8 order.
   table.sort(keys,function(a,b)local x,y=type(a),type(b);if x~=y then return x=='number'end;return a<b end)
   emit(pack('<BI4',6,#keys));for _,key in ipairs(keys)do write(key,depth+1);write(v[key],depth+1)end;active[v]=nil
  else error('Unsupported presentation value type '..t)end
 end
 write(value,0);parts[2]=pack('<I4',bytes);return table.concat(parts)
end
function M.Encode(value,options)
 local native=rawget(_G,'__mk_binary_encode');if type(native)=='function'then return native(value,options)end;return M.EncodeLua(value,options)
end
return M
