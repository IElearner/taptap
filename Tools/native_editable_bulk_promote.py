#!/usr/bin/env python3
"""Promote only numerically checked, relocated ORIGINAL-Urho-derived scenes."""
import argparse
import hashlib
import json
import shutil
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
def read(p):return json.loads(p.read_text())
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
 p=argparse.ArgumentParser();p.add_argument('--workspace',type=Path);p.add_argument('--proofs',type=Path,default=ROOT/'.local-evidence/bulk-derived-checks');p.add_argument('--destination',type=Path,default=ROOT/'ArtSource/Maintained/BulkDerived');a=p.parse_args();source=(a.workspace or Path(read(ROOT/'.local-evidence/bulk-derived-workspace.json')['root'])).resolve();checks=a.proofs.resolve();dest=a.destination.resolve();assert not dest.exists();specs=read(source/'SPECS.json');m=read(source/'MAINTENANCE_MANIFEST.json');models=[read(f)for f in sorted((checks/'relocated-roundtrip-models').glob('model-*.json'))];buildings=[read(f)for f in sorted((checks/'relocated-roundtrip-buildings').glob('building-*.json'))];numeric=read(checks/'relocated-roundtrip-models/NUMERIC.json');relocation=read(checks/'relocation.json');edits=[read(f)for folder in ['edit-proof-models','edit-proof-building']for f in sorted((checks/folder).glob('*.json'))if f.name!='BATCH.json']
 assert len(models)==m['summary']['modelSpecs']and all(r['passed']and r['unchangedModelByteExact']and all(x['byteExact']for x in r['materials'])for r in models)
 assert len(buildings)==m['summary']['completePrefabAssemblies']and all(r['passed']and r['unchangedPrefabByteExact']and all(x['unchangedModelByteExact']for x in r['models'])for r in buildings)
 assert numeric['passed']and numeric['models']==sum(bool(s.get('animations'))for s in specs.values())
 assert relocation['passed']and relocation['scenes']==len(specs)and relocation['models']==len(models)and relocation['buildings']==len(buildings)
 assert len(edits)>=2 and all(r['passed']for r in edits),'Actual vertex and prefab-transform edit controls required'
 assert any(r.get('positionEdits')==1 and not r['unchangedModelByteExact']for r in edits)
 assert any(r.get('editedTransformNodes')and any(x.get('positionEdits')==1 for x in r['models'])for r in edits)
 edit_byte_proof=read(checks/'edit-controls-verified.json');assert edit_byte_proof['passed']
 for row in m['files']:assert sha(source/row['target'])==row['sha256'],row['target']
 shutil.copytree(source,dest,ignore=shutil.ignore_patterns('__pycache__','*.log','*.blend1'))
 evidence=dest/'Evidence';evidence.mkdir();all_animations=[c for r in numeric['rows']for c in r['animations']]
 summary={**m['summary'],'modelByteExact':len(models),'completePrefabXmlByteExact':len(buildings),'prefabNodes':sum(r['nodes']for r in buildings),'prefabComponents':sum(r['components']for r in buildings),'renderedPartReferences':sum(len(r['models'])for r in buildings),'relocatedIndependentScenes':relocation['scenes'],'nativeAnimationModelCombinations':numeric['models'],'nativeAnimationClipCombinations':len(all_animations),'maxJointPositionMM':max(r['maxJointPositionMM']for r in all_animations),'maxJointAngleDegrees':max(r['maxJointAngleDegrees']for r in all_animations),'productionAll665ClipsReexportValidated':False,'originalAuthoringSourceRecovered':False,'runtimeAssetsChanged':False,'rendered':False,'independentOfLegacyPrivateAndHandoff':True,'rawInputCounts':{suffix:sum(Path(r['target']).suffix.lower()==suffix for r in m['files']if r['target'].startswith('Original/'))for suffix in ['.mdl','.ani','.xml','.png','.jpg','.dds']}}
 def save(name,value):
  path=evidence/name;path.write_text(json.dumps(value,ensure_ascii=False,indent=2)+'\n');m['files'].append({'target':path.relative_to(dest).as_posix(),'sha256':sha(path),'bytes':path.stat().st_size,'kind':'CPU derived-editable numerical/byte/relocation evidence'})
 relocation.pop('root',None);save('model-roundtrips.json',models);save('building-roundtrips.json',buildings);save('native-animations.json',numeric);save('independent-open.json',relocation);save('edit-controls.json',edits);save('edit-byte-controls.json',edit_byte_proof);save('VALIDATION.json',summary)
 readme='''# BulkDerived：实际采用原 Urho 输入的独立可编辑维护包

**DERIVED_EDITABLE，不是恢复的原 Tripo/Blender 制作源。** 不读取 Unity 派生网格，不依赖 LegacyPrivate、Handoff 或历史备用包。原始制作源 94+6+7 在各自独立子包，本包不增加其数量。

SPECS/BINDINGS 精确映射 33 mobile、35 byBuilding、35 完整建筑 prefab。包含近景、实际 RiderLOD 与坐姿模型；建筑保留全部 XML 节点、父子关系、Transform、多件模型、原组件属性。Bakery/StoneWorks 按原 ProductionMotion.ApplyInterior 的三项替换展示，并同时保留原 prefab 依赖与 override 记录。

Editable/Models 为每个原 MDL 的派生场景；Editable/Buildings 为完整建筑集合，绝非只取 Structure 件。Original/assets 中原件只读；Editable/Materials 的 XML 是可编辑副本。Blender 材质节点仅预览，原 XML 是材质契约。所有图片为包内相对路径。

## 使用

先把本目录复制到日常工作区：

```sh
python3 maintenance-tools/native_editable_bulk_maintain.py verify
python3 maintenance-tools/native_editable_bulk_maintain.py workspace --output /新的工作区
```

查 BINDINGS.json 对应角色/building 的 model/assembly id，打开 Editable 下相应 .blend。修改 mesh 使用 Edit Mode，修改建筑节点使用对应 Node Empty 的局部 TRS。多个组件共享同一原 MDL 的 mesh 数据；若人为拆开且结果不同，导出会明确拒绝，须显式设计新资源。

```sh
python3 maintenance-tools/native_editable_bulk_maintain.py export-models --archive /工作区 --id model-ID --blender /Blender可执行文件 --output /外部候选
python3 maintenance-tools/native_editable_bulk_maintain.py export-buildings --archive /工作区 --id building-ID --blender /Blender可执行文件 --output /外部候选
```

不编辑的核验使用 roundtrip-models / roundtrip-buildings；create-* 仅用于重新生成派生场景（会覆盖选中 Editable 场景，请先留工作副本）。`--id` 可重复，不填则批量。一次 Blender、单线程 CPU。新候选不会自动替换运行资产。

## 已证实范围与边界

522 MDL 全部无修改逐字节往返；35 完整 XML 全部逐字节往返；557 场景搬到项目外独立打开，全部纹理包内相对，无外链库/自动脚本。41 个近景/坐姿骨架的 idle/walk 共 82 组合使用原 native_rig、原 key-time/track/channel 数值核验。全部模型 skin weights、骨名、inverse-bind、索引/LOD ranges 与其他未编辑原字节保留。

24 production bank 的 665 条实际 clip 绑定及原 UANI 已归档，但不是已经逐条烘焙/重新导出的 665 份动作证据。已找回的制作源关系见独立 AdoptionMap/Production/ActiveProduction。没有虚称原上游场景已找回。

支持保留拓扑的现有顶点位置、同一原顶点一致 UV、原材质 XML、完整建筑节点 TRS。拒绝拓扑增删、拆 UV、骨架重绑/权重更改、morph、新 topology modifier 与不能由 Urho TRS 表示的 shear。位置编辑保留原法线/切线，不自动重算；碰撞骨 bounds 仍保持原值。更大形变/拓扑/碰撞更改需明确扩充转换器。

骨骼动画编辑维护的既有入口以包内 SPECS 默认 idle/walk 为证据范围；未自动把全部原片段嵌入每份 Blender 场景。需要新增片段时，应以 BINDINGS 指明的原 UANI、现有精确保真导入流程生成并核验该片段，不用同名历史候选。

Blender 5.1.2；动作数值工作器需 numpy/scipy（原 native_rig 依赖）。完整指标见 Evidence/VALIDATION.json；这些是 CPU/维护证据，不替代运行 Unity 重导入或全游戏 GPU/平台验收。
'''
 path=dest/'README.md';path.write_text(readme);m['files'].append({'target':'README.md','sha256':sha(path),'bytes':path.stat().st_size,'kind':'honest independent derived editing workflow/limits'})
 m['files']=sorted(m['files'],key=lambda r:r['target']);m['summary']=summary;m['validationPending']=False;m['initialEditableFiles']=[{'target':p.relative_to(dest).as_posix(),'sha256':sha(p),'bytes':p.stat().st_size,'mutable':True,'origin':'derived editable scene/material; not original authoring input'}for p in sorted((dest/'Editable').rglob('*'))if p.is_file()];m['sources']=[];(dest/'MAINTENANCE_MANIFEST.json').write_text(json.dumps(m,ensure_ascii=False,indent=2)+'\n');(ROOT/'Docs/validation/bulk-derived-editable.json').write_text(json.dumps({'schema':'bulk-derived-editable-validation-1','package':dest.relative_to(ROOT).as_posix(),'manifestSHA256':sha(dest/'MAINTENANCE_MANIFEST.json'),'immutableFiles':len(m['files']),'mutableEditableFiles':len(m['initialEditableFiles']),'summary':summary},ensure_ascii=False,indent=2)+'\n');print(json.dumps(summary))
if __name__=='__main__':main()
