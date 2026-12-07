#!/usr/bin/env python3
"""Prepare review copies only; never writes Assets or launches Unity."""
import hashlib,json,shutil
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
FILES={'math':'Runtime/OriginalMeshLod.cs','catalog':'Runtime/TownDistantActorCatalog.cs','view':'Runtime/TownDistantActorView.cs','editor':'Editor/PrepareDistantActorCatalog.cs','tests':'Tests/OriginalMeshLodTests.cs'}
def main():
 out=ROOT/'.local-evidence/mesh-lod-staging';rows=[]
 for name,path in FILES.items():
  source=ROOT/'Tools'/('delivery_mesh_lod_'+name+'.cs');target=out/path;target.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(source,target)
  rows.append(dict(source=source.relative_to(ROOT).as_posix(),stagedPath=target.relative_to(ROOT).as_posix(),sha256=hashlib.sha256(source.read_bytes()).hexdigest()))
 report=dict(schema='original-mesh-lod-staging-1',files=rows,AssetsWritten=False,UnityLaunched=False,GPU=False)
 (ROOT/'Docs/validation/delivery-mesh-lod-staging.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(dict(staged=len(rows),AssetsWritten=False)))
if __name__=='__main__':main()
