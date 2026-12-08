#!/usr/bin/env python3
"""Actual legal postwar QA branch; no new formal conquest work."""
import hashlib,json,subprocess,tempfile,time
from pathlib import Path
G=Path(__file__).resolve().parents[1];P=G.parent;r=Path(tempfile.mkdtemp(prefix='gameplay-stables-qa-',dir=G/'.local-fixtures'));source=G/'.local-fixtures/gameplay-conquest-continue-3v11q1ci/source-run/final.json';plan=G/'.local-fixtures/gameplay-stables-initial-plan.json';bundle=G/'UnityProject/Assets/Game/Resources/LegacyAuthority.lua.txt';ref=G/'.local-fixtures/gameplay-replay300-1c4nblaa/reference-source';sha=lambda f:hashlib.sha256(f.read_bytes()).hexdigest()
# Planner emits JSON object keys for a Lua array; restore only input-command array representation.
p=json.loads(plan.read_text());p['legalPublicCommands']=[p['legalPublicCommands'][str(i)]for i in range(1,len(p['legalPublicCommands'])+1)];(r/'plan.json').write_text(json.dumps(p,ensure_ascii=False,indent=2)+'\n')
m={'qaOnly':True,'formalChallengeStartingInput':False,'actualPostwarParent':str(source),'actualPostwarParentSha256':sha(source),'lineageEvidence':'Docs/validation/gameplay-conquest-novice-final-audit.json','initialActualTick':596070,'sourceAuthorityRulesChanged':False,'resourcesPeopleAnimalsOrTimeInjected':False,'bundleSha256':sha(bundle),'runnerSha256':sha(G/'Tools/gameplay_stables_qa.lua'),'sourceHashes':{str(f.relative_to(P/'LegacyPrivate/LegacyPublish')):sha(f)for f in(P/'LegacyPrivate/LegacyPublish/scripts').rglob('*.lua')}};(r/'meta.json').write_text(json.dumps(m,ensure_ascii=False,indent=2)+'\n');print(r,flush=True);start=time.monotonic()
with(r/'console.log').open('w')as log:
 proc=subprocess.Popen([str(P/'Toolchain/bin/lua'),str(G/'Tools/gameplay_stables_qa.lua'),str(bundle),str(source),str(r/'plan.json'),str(r),str(ref)],stdout=log,stderr=subprocess.STDOUT,cwd=G);(r/'process.json').write_text(json.dumps({'pid':proc.pid,'qaOnly':True}));code=proc.wait()
m.update(exitCode=code,wallSeconds=time.monotonic()-start,outputHashes={f.name:sha(f)for f in r.iterdir()if f.is_file()and f.name!='meta.json'})
for name in['result.json','failure.json','hits.json']:
 if(r/name).exists():m[name]=json.loads((r/name).read_text())
(r/'meta.json').write_text(json.dumps(m,ensure_ascii=False,indent=2)+'\n');(G/'Docs/validation/gameplay-stables-actual-qa.json').write_text(json.dumps({'run':str(r),**m},ensure_ascii=False,indent=2)+'\n');print('exit',code,flush=True);raise SystemExit(code)
