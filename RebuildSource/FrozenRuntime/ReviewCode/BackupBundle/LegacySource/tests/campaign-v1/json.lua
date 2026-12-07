-- Standalone JSON adapter used only by liblua tests (the engine supplies cjson).
local J={}
local function quote(s)return '"'..s:gsub('[%z\1-\31\\"]',function(c)return({['"']='\\"',['\\']='\\\\',['\n']='\\n',['\r']='\\r',['\t']='\\t'})[c]or string.format('\\u%04x',c:byte())end)..'"'end
function J.encode(v)
 local t=type(v);if t=='string'then return quote(v)elseif t=='boolean'or t=='number'then return tostring(v)elseif t=='nil'then return'null'end
 local a={};if #v>0 then for _,x in ipairs(v)do a[#a+1]=J.encode(x)end;return'['..table.concat(a,',')..']'end
 for k,x in pairs(v)do a[#a+1]=quote(k)..':'..J.encode(x)end;table.sort(a);return'{'..table.concat(a,',')..'}'
end
function J.decode(s)
 local i=1;local parse
 local function ws()while s:sub(i,i):match('%s')do i=i+1 end end
 local function str()
  assert(s:sub(i,i)=='"');i=i+1;local out={}
  while i<=#s do local c=s:sub(i,i);i=i+1;if c=='"'then return table.concat(out)end
   if c=='\\'then c=s:sub(i,i);i=i+1
    if c=='u'then local code=assert(tonumber(s:sub(i,i+3),16));i=i+4
     if code>=0xd800 and code<=0xdbff then assert(s:sub(i,i+1)=='\\u');local low=assert(tonumber(s:sub(i+2,i+5),16));code=0x10000+(code-0xd800)*1024+low-0xdc00;i=i+6 end
     c=utf8.char(code)
    else c=assert(({['"']='"',['\\']='\\',['/']='/',b='\b',f='\f',n='\n',r='\r',t='\t'})[c])end
   end
   out[#out+1]=c
  end;error('unterminated JSON string')
 end
 parse=function()
  ws();local c=s:sub(i,i)
  if c=='"'then return str()end
  if c=='['or c=='{'then local object=c=='{';local close=object and'}'or']';i=i+1;ws();local t={};if s:sub(i,i)==close then i=i+1;return t end
   while true do local key;if object then ws();key=str();ws();assert(s:sub(i,i)==':');i=i+1 end;local value=parse();if object then t[key]=value else t[#t+1]=value end
    ws();local nextChar=s:sub(i,i);i=i+1;if nextChar==close then return t end;assert(nextChar==',')
   end
  end
  for text,value in pairs({['true']=true,['false']=false})do if s:sub(i,i+#text-1)==text then i=i+#text;return value end end
  if s:sub(i,i+3)=='null'then i=i+4;return nil end
  local token=s:sub(i):match('^%-?%d+%.?%d*[eE]?[+%-]?%d*');assert(token,'invalid JSON');i=i+#token;return assert(tonumber(token))
 end
 local value=parse();ws();assert(i>#s,'trailing JSON');return value
end
return J
