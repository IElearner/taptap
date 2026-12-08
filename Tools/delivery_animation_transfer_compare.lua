-- SPDX-License-Identifier: AGPL-3.0-only
assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))()
local C=require('platform.Codec');local function read(p)local f=assert(io.open(p,'rb'));local b=f:read('a');f:close();return b end
local root='.local-fixtures/animation-matrix/';local old='.local-evidence/animation-matrix-staging/before-native-ownership/';local index=cjson.decode(read(root..'index.json'));assert(#index.failures==0)
local function pieces(frame)local rows={};for _,row in pairs(frame.workpieces or{})do rows[#rows+1]=C.Encode(row,1)end;table.sort(rows);return table.concat(rows,'\n')end
local function actorProjection(frame)
 local row=C.Clone(frame.units[1]);local graphs=row.animation.objectGraphs;row.animation.objectGraphs=nil
 local normalized={}
 for key,wrapper in pairs(graphs or{})do
  local nodes={};for _,node in pairs(wrapper.graph)do
   local n={};for k,v in pairs(node)do if k~='key'and k~='parent'then n[k]=v end end
   n.parentName=node.parent and wrapper.graph[node.parent]and wrapper.graph[node.parent].name
   nodes[#nodes+1]=C.Encode(n,1)
  end;table.sort(nodes);normalized[key]=nodes
 end
 row.animation.objectGraphRenderContent=normalized
 return C.Encode(row,1)
end
local result={schema='original-transfer-native-ownership-delta-1',cases={},productFilterCaseIds={},actorOutputCaseIds={},rerenderCaseIds={},authorityWorldCreated=false,GPU=false,visualAcceptance=false}
for _,case in ipairs(index.cases)do if case.id:find('collectOutput',1,true)or case.id:find('placeMaterial',1,true)then
 local changes={};local product,actor=false,false
 for _,sample in ipairs(case.samples)do
  local a=C.Decode(read(old..sample.file));local b=C.Decode(read(root..sample.file));local pp=pieces(a)~=pieces(b);local aa=actorProjection(a)~=actorProjection(b)
  product=product or pp;actor=actor or aa
  if pp or aa then changes[#changes+1]={phase=sample.meta.phase,productFilterChanged=pp,actorOutputChanged=aa}end
 end
 result.cases[#result.cases+1]={id=case.id,productFilterChanged=product,actorOutputChanged=actor,phaseChanges=changes,sourceOwnership=case.samples[1].meta.ownership}
 if product then result.productFilterCaseIds[#result.productFilterCaseIds+1]=case.id end
 if actor then result.actorOutputCaseIds[#result.actorOutputCaseIds+1]=case.id end
 if product or actor then result.rerenderCaseIds[#result.rerenderCaseIds+1]=case.id end
end end
result.rerenderSelect=table.concat(result.rerenderCaseIds,';')
local f=assert(io.open('Docs/validation/delivery-animation-transfer-ownership-delta.json','wb'));f:write(cjson.encode(result));f:close()
local f=assert(io.open('.local-evidence/animation-matrix-staging/transfer-ownership-select.txt','wb'));f:write(result.rerenderSelect);f:close()
print('TRANSFER_OWNERSHIP_DELTA',#result.cases,#result.productFilterCaseIds,#result.actorOutputCaseIds,#result.rerenderCaseIds)
