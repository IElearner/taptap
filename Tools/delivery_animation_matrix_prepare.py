#!/usr/bin/env python3
"""Generate executable original presentation QA inputs, not gameplay snapshots.
No Unity, GPU, authority commands, commits or remote writes.
"""
import argparse,hashlib,json,os,subprocess
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--priority',action='store_true',help='First missing banks/roles only');a=p.parse_args()
 out=ROOT/'.local-fixtures/animation-matrix';out.mkdir(parents=True,exist_ok=True)
 catalog=json.loads((ROOT/'.local-fixtures/runtime-catalog.json').read_text());roles=sorted(catalog['actors']['mobile'])
 prior=json.loads((ROOT.parent/'Captures/PlayerProfessions/index.json').read_text());seen_roles=set();seen_clips=set();seen_kinds=set()
 for case in prior:
  for s in case['samples']:seen_roles.add(s['role']);seen_clips.add(s['clip']);seen_kinds.add(s.get('building'))
 priority=['htCoalMine','htIronMine','htTannery','htIronSmithy','htMetallurgists','htArmorSmithy','htWeaponSmithy','htArmorWorkshop','htStables']
 config=dict(roles=roles,priority=priority,onlyPriority=a.priority,missingRoles=sorted(set(roles)-seen_roles),production=sorted(catalog['production']),buildings=sorted(catalog['actors']['byBuilding']))
 (out/'config.json').write_text(json.dumps(config))
 harness=r'''assert(loadfile('UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt'))();assert(loadfile('Tools/spatial_math.lua'))()
local function read(p)local f=assert(io.open(p,'rb'));local b=f:read('a');f:close();return b end
local function write(p,b)local f=assert(io.open(p,'wb'));f:write(b);f:close()end
local out='.local-fixtures/animation-matrix/';local config=cjson.decode(read(out..'config.json'));local M=assert(loadfile('Tools/delivery_animation_matrix.lua'))();M.Initialize()
local Codec=require('platform.Codec');local cases,failures,dispositions={},{},{};local work=M.WorkCases();local priority={};for i,k in ipairs(config.priority)do priority[k]=i end
table.sort(work,function(a,b)local pa,pb=priority[a.kind]or 99,priority[b.kind]or 99;if pa~=pb then return pa<pb end;if a.kind~=b.kind then return a.kind<b.kind end;if a.recipe~=b.recipe then return a.recipe<b.recipe end;return a.stage<b.stage end)
local function emit(label,call)
 local sample={};for i,phase in ipairs({0,.25,.5,.75,.999})do
  local okay,frame,geometry,meta=xpcall(function()return call(phase)end,debug.traceback)
  if not okay then failures[#failures+1]={case=label,phase=phase,error=frame};return end
  meta.animationLayers=frame.units[1].animation.layers
  local file=label..'-'..i..'.exact2.json';local geo=label..'-'..i..'.mkg';write(out..file,Codec.Encode(frame,1));write(out..geo,geometry)
  sample[#sample+1]={file=file,geometry=geo,meta=meta}
 end
 cases[#cases+1]={id=label,samples=sample,presentationQA=true,authorityWorldCreated=false}
 print('MATRIX',#cases,label);io.stdout:flush()
end
for _,c in ipairs(work)do if not config.onlyPriority or priority[c.kind]then emit(c.kind..'-r'..c.recipe..'-s'..c.stage,function(phase)return M.Work(c.kind,c.recipe,c.stage,phase)end)end end
for _,c in ipairs(M.TransferCases())do if not config.onlyPriority or priority[c.kind]then emit(c.kind..'-r'..c.recipe..'-'..c.mode..'-b'..c.index,function(p)return M.Transfer(c.kind,c.recipe,c.mode,c.index,p)end)end end
if not config.onlyPriority then
 emit('htFarm-field-harvest',function(p)return M.Field('htFarm',nil,'harvest',p)end)
 emit('htFarm-field-sow',function(p)return M.Field('htFarm',nil,'sow',p)end)
 for _,phase in ipairs({'prepare','outside','post'})do emit('htFishermans-field-'..phase,function(p)return M.Field('htFishermans','gsFisherCatch',phase,p)end)end
 local seen={};for _,case in ipairs(work)do seen[case.kind]=true end
 for _,kind in ipairs(config.buildings)do if not seen[kind]and kind~='htFarm'and kind~='htFishermans'then if require('reborn.Catalog').buildings[kind]then emit(kind..'-appearance',function(p)return M.Appearance(kind,p)end)else dispositions[#dispositions+1]={building=kind,classification='registered-appearance-outside-current-simulation-catalog',RoomFixtureGenerated=false}end end end
end
local defs=require('data.Definitions')
for _,role in ipairs(config.roles)do
 local needed=not config.onlyPriority;for _,missing in ipairs(config.missingRoles)do if role==missing then needed=true end end
 if needed then
  local modes={'idle','walk'};if(defs.units[role]or{}).isSoldier then modes={'idle','walk','attack','guard','die'}end
  for _,mode in ipairs(modes)do emit(role..'-'..mode,function(phase)return M.Base(role,mode,phase)end)end
 end
end
write(out..'index.json',cjson.encode({schema='original-animation-matrix-1',cases=cases,failures=failures,dispositions=dispositions,presentationQA=true,authorityWorldCreated=false,unityRendered=false}))
if #failures>0 then print('MATRIX_FAILURES',#failures);os.exit(1)end
'''
 script=out/'generate.lua';script.write_text(harness);log=ROOT/'.local-evidence/animation-matrix-staging/generate.log';log.parent.mkdir(parents=True,exist_ok=True)
 with log.open('w')as f:status=subprocess.run([str(ROOT.parent/'Toolchain/bin/lua'),str(script)],cwd=ROOT,stdout=f,stderr=subprocess.STDOUT).returncode
 path=out/'index.json';index=json.loads(path.read_text(errors='replace'))if path.exists()else dict(cases=[],failures=[{'type':'generator-aborted','log':str(log.relative_to(ROOT))}])
 generated_roles=set();generated_kinds=set();generated_clips=set()
 for c in index['cases']:
  for s in c['samples']:
   meta=s['meta'];generated_roles.add(meta['role']);generated_clips.add(meta['selectedClip']);generated_kinds.add(meta.get('building'))
 report=dict(schema='delivery-original-animation-matrix-1',priorCapture=dict(cases=len(prior),frames=sum(x['frames']for x in prior),roles=sorted(seen_roles),uniqueClipNames=len(seen_clips),missingRoles=sorted(set(roles)-seen_roles),missingProductionBanks=sorted(set(catalog['production'])-seen_kinds),missingBuildingAppearances=sorted(set(catalog['actors']['byBuilding'])-seen_kinds)),currentSource=dict(baseRoles=len(roles),buildingAppearances=len(catalog['actors']['byBuilding']),productionBanks=len(catalog['production']),baseClipEntries=sum(len(v['clips'])for v in catalog['actors']['mobile'].values()),productionClipEntries=sum(len(v['clips'])for v in catalog['production'].values())),generated=dict(cases=len(index['cases']),frames=sum(len(c['samples'])for c in index['cases']),roles=sorted(generated_roles),buildings=sorted(x for x in generated_kinds if x),uniqueClipNames=len(generated_clips),missingProductionBanks=sorted(set(catalog['production'])-generated_kinds),failures=index['failures'],index=path.relative_to(ROOT).as_posix(),indexSHA256=hashlib.sha256(path.read_bytes()).hexdigest()if path.exists()else None),dispositions=index.get('dispositions',[]),priorityOnly=a.priority,presentationQA=True,authorityWorldCreated=False,unityRendered=False,GPU=False,passed=status==0,scope='Original immutable recipe stage plans and original playback/attachment/object/room/mounted code; isolated display inputs, not legal gameplay or visual acceptance. Unselected source clips remain explicit gaps.')
 coverage=[]
 for scope,definitions in [('base-role',catalog['actors']['mobile']),('building-appearance',catalog['actors']['byBuilding']),('production-bank',catalog['production'])]:
  for key,d in sorted(definitions.items()):
   projected=set();prior_names=set()
   for case in index['cases']:
    for sample in case['samples']:
     meta=sample['meta']
     if (scope=='base-role' and meta['role']==key and not meta.get('building'))or(scope!='base-role'and meta.get('building')==key):projected.add(meta['selectedClip'])
   for case in prior:
    for sample in case['samples']:
     if (scope=='base-role'and sample['role']==key and not sample.get('building'))or(scope!='base-role'and sample.get('building')==key):prior_names.add(sample['clip'])
   source=set(d.get('clips',{}));coverage.append(dict(scope=scope,key=key,sourceClipEntries=len(source),priorCapturedClipNames=sorted(prior_names&source),generatedClipNames=sorted(projected&source),sourceClipNamesNotInPriorCaptures=sorted(source-prior_names),sourceClipNamesNotInGeneratedMatrix=sorted(source-projected),matrixActuallyRendered=False))
 report['coverageRows']=coverage
 report['sourceSnapshotAudit']=[dict(path='saves/peace-population-300.json',sourceRestore=True,priorCaptureUsed=True),dict(path='saves/workflow-town-v43-review.json',sourceRestore=False,reason='Original Game.Restore road migration fails; not converted or used'),*[dict(path='saves/'+name+'.json',sourceRestore=False,reason='Original Game.Restore baseline/version incompatible; not converted or used')for name in ['full-chain-test','fixed-map-interaction-v8','road-walk-review-v12']]]
 report['limitations']=['Projected clips are CPU source fixtures until actual Camera.Render captures exist','All source clip entries are listed; unprojected handoff/slot/field variants remain gaps','Base phase samples do not prove gameplay military execution','Outdoor fields use original actor-at-resource local frame; no invented crop/river world placement','Post-bone bow/fishing line and effects require ordinary session capture; this harness explicitly excludes those finalizers','htMarket appearance is registered but absent in current original simulation Catalog; no synthetic recipe or room constructed']
 (ROOT/'Docs/validation/delivery-animation-matrix.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print(json.dumps(dict(passed=report['passed'],cases=report['generated']['cases'],frames=report['generated']['frames'],failures=len(index['failures']))));return status
if __name__=='__main__':raise SystemExit(main())
