-- SPDX-License-Identifier: AGPL-3.0-only
-- Read-only inspection of an actual exact snapshot. Never used by the formal
-- authority or NativeSave. Its unchanged 64MiB refusal is recorded explicitly.
return function(path,Codec)
 local file=assert(io.open(path,'rb'));local raw=file:read('*a');file:close()
 local okay,data,generation=pcall(Codec.Decode,raw)
 local evidence={nativeDecodeAccepted=okay,nativeMaxPayloadBytes=Codec.maxPayloadBytes,actualPayloadBytes=#raw,readOnlyDiagnostic=true,authorityInput=false}
 if okay then return data,evidence end
 assert(#raw>Codec.maxPayloadBytes and tostring(data):find('invalid save size',1,true),'original decode refused for a reason other than size')
 evidence.nativeDecodeFailure='invalid save size';evidence.independentExactTagReader=true
 local outer=cjson.decode(raw)
 assert(type(outer)=='table'and outer.schema==Codec.schema and type(outer.generation)=='number'and math.type(outer.generation)=='integer'and outer.generation>=1)
 local function expand(v,depth)
  assert(depth<100,'diagnostic nesting exceeds original format')
  if type(v)=='string'then
   local prefix,body=v:sub(1,1),v:sub(2)
   if prefix=='s'then return body end
   if prefix=='i'then local n=tonumber(body);assert(n and math.type(n)=='integer');return n end
   assert(prefix=='f'and #body==16 and body:match('^[0-9a-f]+$'))
   local bytes=body:gsub('..',function(s)return string.char(tonumber(s,16))end);local n=string.unpack('>d',bytes);assert(n==n and math.abs(n)<math.huge);return n
  end
  if type(v)~='table'then assert(type(v)=='boolean'or v==nil);return v end
  assert(v[1]=='t'and #v%2==1);local result={}
  for i=2,#v,2 do
   local key=expand(v[i],depth+1)
   assert(type(key)=='string'or(type(key)=='number'and key%1==0));assert(result[key]==nil)
   result[key]=expand(v[i+1],depth+1)
  end
  return result
 end
 data=expand(outer.data,0)
 -- This is stronger than a numerical/tolerant comparison: every original
 -- integer tag, IEEE754 bit, key and value must re-encode to the actual bytes.
 assert(Codec.Encode(data,outer.generation)==raw,'read-only exact snapshot roundtrip differs')
 evidence.originalEncodeRoundtripByteExact=true
 return data,evidence
end
