"""Low concurrency, restartable Blender CPU-only derived maintenance batch."""
import bpy
import json
import sys
import traceback
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
import native_editable_blender as model
import native_editable_assembly_blender as assembly
def main():
 args=sys.argv[sys.argv.index('--')+1:];mode=args[0];root=Path(args[1]).resolve();out=Path(args[2]).resolve();specs=json.loads((root/'SPECS.json').read_text());selected=set(args[3:]);out.mkdir(parents=True,exist_ok=True);models=mode.endswith('models');create=mode.startswith('create');rows=[]
 for identity,spec in sorted(specs.items()):
  if (spec['kind']!='complete-original-prefab-assembly')!=models or(selected and identity not in selected):continue
  folder='Models'if models else'Buildings';scene=root/'Editable'/folder/(identity+'.blend');report=out/(identity+'.json')
  if report.is_file():
   old=json.loads(report.read_text())
   if old.get('passed')and scene.is_file():rows.append(old);continue
  try:
   if create:
    if scene.exists():scene.unlink()
    result=model.create(root,spec,scene)if models else assembly.create(root,spec,specs,scene)
   else:
    destination=out/identity
    if destination.exists():
     import shutil
     shutil.rmtree(destination)
    result=model.export(root,spec,scene,destination,edit=mode=='edit-proof-models')if models else assembly.export(root,spec,specs,scene,destination,mode=='edit-proof-building')
    if mode.startswith('roundtrip'):
     parts=[result]if models else result['models']
     assert all(p['unchangedModelByteExact']and all(m['byteExact']for m in p['materials'])for p in parts),'No-edit roundtrip changed original model/material bytes; use export for intentional edits'
     if not models:assert result['unchangedPrefabByteExact'],'No-edit roundtrip changed original XML; use export for intentional transforms'
   result['passed']=True
  except Exception as error:result={'id':identity,'passed':False,'error':str(error),'traceback':traceback.format_exc()};print(result['traceback'],flush=True)
  report.write_text(json.dumps(result,indent=2)+'\n');rows.append(result);print('DERIVED_BULK_PROGRESS',mode,len(rows),identity,result['passed'],flush=True)
  (out/'BATCH.json').write_text(json.dumps({'mode':mode,'count':len(rows),'passed':all(r['passed']for r in rows),'rows':[{'id':r['id'],'passed':r['passed']}for r in rows]},indent=2)+'\n')
 if not all(r['passed']for r in rows):raise RuntimeError('Some original derived maintenance entries failed; see per-entry reports')
if __name__=='__main__':main()
