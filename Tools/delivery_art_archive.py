#!/usr/bin/env python3
"""Archive verified explicit adopted sources without overwriting anything.

Default: dry-run manifest only. --apply requires a fresh/compatible destination.
Never runs original scripts, Blender, importers, or Git. Editable/ stays untouched.
"""
import argparse
import json
import os
from pathlib import Path
import shutil
import tempfile
from datetime import datetime, timezone
from delivery_audit import ROOT, sha
from delivery_art_audit import SOURCE, ASSETS, TRANSFER, safe


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--selection',type=Path,default=ROOT/'Docs/validation/delivery-art-selection.json')
    p.add_argument('--destination',type=Path)
    p.add_argument('--apply',action='store_true')
    p.add_argument('--source',action='append',help='Exact source path subset; repeatable. Default: all eligible explicit sources.')
    p.add_argument('--output',type=Path,default=ROOT/'Docs/validation/delivery-art-archive-plan.json')
    args=p.parse_args()
    if args.apply and not args.destination:p.error('--apply requires --destination')
    selected=json.loads(args.selection.read_text()); inventory=json.loads(TRANSFER.read_text())['files']
    if selected['transferSHA256']!=sha(TRANSFER):raise SystemExit('Transfer inventory changed; regenerate selection.')
    sources=[r for r in selected['sources'] if r['archiveEligible'] and (not args.source or r['path'] in args.source)]
    if args.source and set(args.source)-{r['path'] for r in sources}:raise SystemExit('Requested source is absent or not eligible.')
    scripts={s['path']:s for s in selected['exportScripts']}
    chosen_scripts={s for r in sources for s in r['exportScriptCandidates']}
    pending=list(chosen_scripts)
    while pending:
        current=pending.pop()
        row=scripts.get(current,{})
        refs=list(row.get('localImports',[]))
        refs += [r['path'].removeprefix('LegacySource/') for d in selected['staticResourceDependencyPlan'] if d['script']==current for r in d['resolved'] if r['path'].startswith('LegacySource/') and r['path'].endswith('.py')]
        for name in refs:
            if name not in chosen_scripts:chosen_scripts.add(name);pending.append(name)
    entries={}
    def add(original,kind,expected=None):
        if not safe(original):raise SystemExit('Unsafe source path in selection.')
        record=inventory.get(original)
        if not record:raise SystemExit('Missing original inventory record: '+original)
        prefix,relative=original.split('/',1)
        base=SOURCE if prefix=='LegacySource' else ASSETS.parent
        source=base/relative
        if not source.resolve().is_relative_to(base.resolve()) or not source.is_file():raise SystemExit('Missing or escaping original: '+original)
        digest=sha(source)
        if digest!=record['sha256'] or (expected and digest!=expected):raise SystemExit('Original hash mismatch: '+original)
        # Put the legacy assets beside docs/scripts so original relative roots
        # can be adapted without dependence on BackupBundle's directory layout.
        target='LegacySource/'+relative
        if target in entries:
            if entries[target]['sha256']!=digest:raise SystemExit('Conflicting source target: '+target)
            return
        entries[target]=dict(source=original,target=target,sha256=digest,bytes=source.stat().st_size,kind=kind)
    for row in sources:
        add('LegacySource/'+row['path'],'editable-original',row['sha256'])
        for runtime in sorted({x for a in row['associations'] for x in a['runtime']} | set(row['runtimeTextureContext'])):
            add('LegacyPublish/assets/'+runtime,'runtime-input-or-texture; not an editable-source substitute')
    for name in sorted(chosen_scripts):add('LegacySource/'+name,'original-export-or-helper-script',scripts.get(name,{}).get('sha256'))
    for dependency in selected['staticResourceDependencyPlan']:
        if dependency['script'] not in chosen_scripts:continue
        for resolved in dependency['resolved']:
            if resolved['manifestHashMatches']:add(resolved['path'],'statically-resolved-export-dependency',resolved['sha256'])
    plan=dict(schema='merchant-knights-delivery-art-archive-1',createdAt=datetime.now(timezone.utc).isoformat(),
              selectionSHA256=sha(args.selection),mode='apply' if args.apply else 'dry-run',
              selectedEditableSources=len(sources),files=[entries[k] for k in sorted(entries)],
              bytes=sum(r['bytes'] for r in entries.values()),existingEditableModified=False,
              wholeGameComplete=False,independentOpenVerified=False,exportExecuted=False,
              gaps=selected['summary']['explicitMissingSources'],
              warning='This is a bounded maintenance candidate archive. Original scripts may overwrite runtime outputs or reconstruct scenes; never execute automatically. Unresolved static configs/internal Blender links and production ancestry remain pending.')
    if args.apply:
        destination=args.destination.expanduser().absolute()
        if destination.is_symlink():raise SystemExit('Destination symlinks are refused.')
        resolved=destination.resolve()
        # Actual project authoring area is deliberately outside this tool's writes.
        if resolved==ROOT or ROOT.is_relative_to(resolved) or resolved.is_relative_to(ROOT/'ArtSource') or resolved.is_relative_to(ROOT/'UnityProject'):
            raise SystemExit('Refusing project/ArtSource/UnityProject destination.')
        archive_manifest=dict(schema='merchant-knights-maintained-art-archive-1',
                              selectionSHA256=plan['selectionSHA256'],files=plan['files'],
                              wholeGameComplete=False,independentOpenVerified=False,exportExecuted=False,
                              warning=plan['warning'])
        metadata=json.dumps(archive_manifest,ensure_ascii=False,indent=2)+'\n'
        metadata_path=destination/'MAINTENANCE_MANIFEST.json'
        if metadata_path.is_symlink() or (metadata_path.exists() and metadata_path.read_text()!=metadata):
            raise SystemExit('Refusing different existing maintenance manifest.')
        # Preflight every target before copying any bytes. Existing different
        # files fail the entire operation; identical files are retained.
        for row in entries.values():
            target=destination/row['target']
            if not target.resolve().is_relative_to(resolved):raise SystemExit('Destination path escapes through symlink.')
            if target.exists() and (not target.is_file() or sha(target)!=row['sha256']):raise SystemExit('Refusing existing different target: '+row['target'])
        destination.mkdir(parents=True,exist_ok=True)
        for row in entries.values():
            target=destination/row['target']
            if target.exists():continue
            prefix,relative=row['source'].split('/',1);base=SOURCE if prefix=='LegacySource' else ASSETS.parent
            target.parent.mkdir(parents=True,exist_ok=True)
            # Exclusive creation: concurrent writers cannot be overwritten.
            with (base/relative).open('rb') as src,target.open('xb') as dst:shutil.copyfileobj(src,dst)
            if sha(target)!=row['sha256']:raise SystemExit('Copied file hash mismatch: '+row['target'])
        if not metadata_path.exists():
            with metadata_path.open('x') as stream:stream.write(metadata)
        plan['copiedOrVerifiedFiles']=len(entries)
    args.output.parent.mkdir(parents=True,exist_ok=True)
    args.output.write_text(json.dumps(plan,ensure_ascii=False,indent=2)+'\n')
    print(json.dumps({k:v for k,v in plan.items() if k not in ('files','gaps','warning')},ensure_ascii=False))

if __name__=='__main__':main()
