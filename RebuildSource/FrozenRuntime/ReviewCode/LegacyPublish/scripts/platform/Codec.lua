-- SPDX-License-Identifier: AGPL-3.0-only
-- A data save, not an engine Scene archive. All numeric values retain their type and bits.
local C={schema='kam-lua-exact-2',legacySchema='kam-lua-exact-1',maxPayloadBytes=64*1024*1024}
local function scalar(v)
 if math.type(v)=='integer'then return 'i'..tostring(v)end
 assert(v==v and math.abs(v)<math.huge,'nonfinite save value')
 return 'f'..(string.pack('>d',v):gsub('.',function(b)return string.format('%02x',b:byte())end))
end
local function pack(v,seen,depth)
 assert(depth<100,'save nesting too deep');local ty=type(v)
 if ty=='number'then return {t='n',v=scalar(v)}end
 if ty~='table'then assert(ty=='string'or ty=='boolean'or ty=='nil','unsupported save value '..ty);return v end
 assert(not seen[v],'cyclic game state');seen[v]=true
 local keys={};for k in pairs(v)do assert(type(k)=='string'or(type(k)=='number'and k%1==0),'unsupported save key');keys[#keys+1]=k end
 table.sort(keys,function(a,b)if type(a)~=type(b)then return type(a)<type(b)end;return a<b end)
 local rows={};for _,k in ipairs(keys)do rows[#rows+1]={k=pack(k,seen,depth+1),v=pack(v[k],seen,depth+1)}end;seen[v]=nil;return {t='t',v=rows}
end
local function unpackValue(v,depth)
 assert(depth<100,'save nesting too deep');if type(v)~='table'then assert(type(v)=='string'or type(v)=='boolean'or v==nil,'bad scalar');return v end
 if v.t=='n' then
  assert(type(v.v)=='string','bad numeric tag');local p,s=v.v:sub(1,1),v.v:sub(2)
  if p=='i'then local n=tonumber(s);assert(n and math.type(n)=='integer','bad integer');return n end
  assert(p=='f'and #s==16 and s:match('^[0-9a-f]+$'),'bad double');local raw=s:gsub('..',function(x)return string.char(tonumber(x,16))end);local n=string.unpack('>d',raw);assert(n==n and math.abs(n)<math.huge,'bad double');return n
 end
 assert(v.t=='t'and type(v.v)=='table','bad table tag');local out={}
 for _,row in ipairs(v.v)do assert(type(row)=='table'and row.v~=nil,'bad table entry');local k=unpackValue(row.k,depth+1);assert(type(k)=='string'or(type(k)=='number'and k%1==0),'bad key');assert(out[k]==nil,'duplicate save key');out[k]=unpackValue(row.v,depth+1)end;return out
end
function C.Clone(value)local function copy(v,seen)if type(v)~='table'then return v end;assert(not seen[v],'cyclic game state');seen[v]=true;local t={};for k,x in pairs(v)do t[k]=copy(x,seen)end;seen[v]=nil;return t end;return copy(value,{})end
-- Flat tagged arrays avoid allocating a {k,v} object and number object for
-- every property. Numeric tags still preserve integer types and double bits.
local function compact(v,seen,depth)
 assert(depth<100,'save nesting too deep');local ty=type(v)
 if ty=='number'then return scalar(v)end
 if ty=='string'then return's'..v end
 if ty~='table'then assert(ty=='boolean'or ty=='nil','unsupported save value '..ty);return v end
 assert(not seen[v],'cyclic game state');seen[v]=true
 local keys={};for k in pairs(v)do assert(type(k)=='string'or(type(k)=='number'and k%1==0),'unsupported save key');keys[#keys+1]=k end
 table.sort(keys,function(a,b)if type(a)~=type(b)then return type(a)<type(b)end;return a<b end)
 local out={'t'};for _,k in ipairs(keys)do out[#out+1]=compact(k,seen,depth+1);out[#out+1]=compact(v[k],seen,depth+1)end
 seen[v]=nil;return out
end
local function expand(v,depth)
 assert(depth<100,'save nesting too deep');local ty=type(v)
 if ty=='string'then
  if v:sub(1,1)=='s'then return v:sub(2)end
  return unpackValue({t='n',v=v},depth)
 end
 if ty~='table'then assert(ty=='boolean'or ty=='nil','bad compact scalar');return v end
 assert(v[1]=='t'and #v%2==1,'bad compact table');local out={}
 for i=2,#v,2 do
  local k=expand(v[i],depth+1)
  assert(type(k)=='string'or(type(k)=='number'and k%1==0),'bad key')
  assert(out[k]==nil,'duplicate save key');out[k]=expand(v[i+1],depth+1)
 end
 return out
end
function C.Encode(snapshot,generation)
 assert(cjson and cjson.encode,'JSON codec unavailable');return cjson.encode({schema=C.schema,generation=generation or 1,data=compact(snapshot,{},0)})
end
function C.EncodeLegacy(snapshot,generation)
 assert(cjson and cjson.encode,'JSON codec unavailable');return cjson.encode({schema=C.legacySchema,generation=generation or 1,data=pack(snapshot,{},0)})
end
function C.Decode(payload)
 assert(type(payload)=='string'and #payload<=C.maxPayloadBytes,'invalid save size');local outer=cjson.decode(payload);assert(type(outer)=='table'and(outer.schema==C.schema or outer.schema==C.legacySchema),'incompatible save format');assert(type(outer.generation)=='number'and outer.generation>=1 and outer.generation%1==0,'invalid save generation');return(outer.schema==C.schema and expand or unpackValue)(outer.data,0),outer.generation
end
function C.Exact(a,b)
 if type(a)~=type(b)then return false end
 if type(a)=='number'then return a==b and math.type(a)==math.type(b)and string.pack('>d',a)==string.pack('>d',b)end
 if type(a)~='table'then return a==b end
 for k,v in pairs(a)do if not C.Exact(v,b[k])then return false end end;for k in pairs(b)do if a[k]==nil then return false end end;return true
end
return C
