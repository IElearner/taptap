#!/usr/bin/env python3
"""Promote only the verified six-source production supplement; preserve dining94."""
import argparse
import hashlib
import json
import shutil
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
def sha(path):return hashlib.sha256(path.read_bytes()).hexdigest()
def read(path):return json.loads(path.read_text())
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--archive',type=Path,required=True);p.add_argument('--relocation',type=Path,required=True);p.add_argument('--editable-relocation',type=Path,required=True);p.add_argument('--destination',type=Path,default=ROOT/'ArtSource/Maintained/Production');a=p.parse_args();source=a.archive.resolve();dest=a.destination.resolve()
 assert not dest.exists(),'Fresh independent destination required; existing source packages are never overwritten'
 parent=ROOT/'ArtSource/Maintained/MAINTENANCE_MANIFEST.json';parent_sha=sha(parent);assert len(read(parent)['sources'])==94
 manifest=read(source/'MAINTENANCE_MANIFEST.json');evidence=read(a.relocation)
 assert len(manifest['sources'])==6 and evidence['sourceScenes']==6 and evidence['archiveRelocatedOutsideProject'] and evidence['allArchiveFilesVerified']
 assert len(evidence['open']['files'])==6 and evidence['open']['complete']
 ids={r['source'] for r in manifest['sources']}
 assert {r['source']for r in evidence['open']['files']}==ids
 for r in evidence['open']['files']:
  assert r['sourceUnchanged'] and not r['autoexec'] and not r['unresolvedImages'] and not r['linkedLibraries']
  assert all(i['insideArchive'] and i['relativePath'].startswith('//') for i in r['images'])
 assert {r['source']for r in evidence['conversions']}==ids
 assert all(r['passed'] and not r['runtimeReplaced'] for r in evidence['conversions'])
 assert len(evidence['editableWorkspaces'])==6
 for opened in evidence['editableWorkspaces']:assert opened['complete'] and opened['files'][0]['editableCopyReopened']
 moved=read(a.editable_relocation);assert moved['sceneCount']==6 and moved['allImagesRelativeAndInternal'] and len(moved['workspaces'])==6
 for r in manifest['files']:
  path=source/r['target'];assert path.resolve().is_relative_to(source) and sha(path)==r['sha256'],r['target']
 shutil.copytree(source,dest)
 files={r['target']:r for r in manifest['files']}
 def record(name,kind):
  path=dest/name;files[name]={'target':name,'sha256':sha(path),'bytes':path.stat().st_size,'kind':kind}
 def metadata(name,value):
  (dest/name).write_text(json.dumps(value,ensure_ascii=False,indent=2)+'\n');record(name,'independent validation evidence')
 # Evidence is relative and bounded; omit transient host paths from publication.
 opened=evidence['open']
 for row in opened['files']:
  for image in row['images']:image.pop('declaredPath',None)
 metadata('OPEN_VALIDATION.json',opened)
 metadata('CONVERSION_VALIDATION.json',{'schema':'production-source-native-conversion-1','profiles':evidence['conversions'],'all23ClipsReexported':False,'representatives':6,'unityReimportVerified':False})
 workspace=[]
 for item in evidence['editableWorkspaces']:
  row=item['files'][0];workspace.append({'source':row['source'],'sourceUnchanged':row['sourceUnchanged'],'editableCopyReopened':row['editableCopyReopened'],'geometryRigActionSHA256':row['reopenedGeometryRigActionSHA256'],'relativeImagesVerified':all(i['insideArchive'] and i['relativePath'].startswith('//')for i in row['images'])})
 metadata('EDITABLE_VALIDATION.json',{'schema':'production-source-editable-workspace-1','relocatedOutsideProject':True,'requiresLegacyPrivate':False,'profiles':workspace,'relocatedEditableReopen':moved,'rendered':False})
 source_map=read(dest/'SOURCE_MAP.json')
 for row in source_map['sources']:
  conversion=next(c for c in evidence['conversions'] if c['source']==row['source'])
  row['independentOpen']='verified with exact relative textures after archive relocation outside project; embedded execution disabled'
  row['numericReexport']={'representativeClip':next(s['clips'][0]['name']for s in manifest['sources']if s['source']==row['source']),'passed':True,'maxJointPositionMM':conversion['maxJointPositionMM'],'maxJointAngleDegrees':conversion['maxJointAngleDegrees'],'allSourceClipsReexported':False}
 source_map['maintenancePromotion']={'destination':'ArtSource/Maintained/Production','sources':6,'clipsLinked':23,'nativeRepresentativeConversionsVerified':6,'relativeTextureClosureVerified':True,'wholeGameSourceComplete':False}
 (dest/'SOURCE_MAP.json').write_text(json.dumps(source_map,ensure_ascii=False,indent=2)+'\n')
 manifest['sources']=source_map['sources']
 record('SOURCE_MAP.json','exact adopted-output/source map; whole-game gaps explicit')
 readme='''# 已采用生产动作制作源补包

本包独立保存 6 份原 Blender 场景，来自正式采用 manifest 的内容 SHA 字段，与冻结交接清单逐字节相符；不是按目录新旧或外观选稿。关联范围为 23 个生产 clips：锯木工作 1、武器木工工作/材料阶段 6、甲胄木工工作/材料阶段 6、石工作坊搬运/装卸 10。原有父目录的 94 份就餐/屋顶源清单保持原样，本包不混入其中。

包含 8 张精确原纹理、3 个原角色 MDL 输入、23 份正式 UANI 参考、4 份采用 manifest，以及原制作/转换脚本。MDL 是原工作流的输入/数值参考，未冒充 Blender 制作源。`relative-image-map.json` 只按场景实际图像路径的精确 assets 后缀映射，保留所有原 .blend 字节；维护工具打开时在内存重定向为相对路径。

已在项目外新路径独立核验全部文件，并 CPU 打开全部 6 个场景：无缺图、无外链库、未执行嵌入脚本、未渲染、未修改原件。每场景 1 个代表动作，共 6 个，经原 native_rig 的坐标基与 UANI writer，在原 key-time 网格重新导出并逐关节对照通过。最大误差约 0.000865 mm / 0.000239 度；未替换运行输出。仅 6 个代表动作经过重导出，不能据此声称 23 个 clips 全部重导出或 Unity 重导入通过。

## 独立维护

在本包根运行（Python 3；Blender 5.1.2；数值转换另需 numpy 2.0.2 / scipy 1.13.1）：

```sh
python3 maintenance-tools/maintain.py verify
python3 maintenance-tools/maintain.py open --blender /绝对路径/Blender --output /新路径/打开检查
python3 maintenance-tools/maintain.py convert --source 'LegacySource/docs/recovery/production-motion-v3/wood-actions-v4/htSawmill/work.blend' --blender /绝对路径/Blender --numeric-python /数值venv/bin/python --output /新路径/转换检查
python3 maintenance-tools/maintain.py workspace --source 'LegacySource/docs/recovery/production-motion-v3/wood-actions-v4/htSawmill/work.blend' --blender /绝对路径/Blender --output /新路径/编辑工作区
```

`workspace` 生成 Archive 与 Editable 两个子目录。Editable 场景的图像使用指向同工作区 Archive 的相对路径，可整体移动后打开；保存后已重新打开并核对几何、骨架及动作曲线指纹。请在 Editable 副本中修改，不覆盖包内原件。所有输出要求新工作区；所有入口先验证包内 SHA，不依赖 LegacyPrivate、备用包或 Unity。

## 精确边界

`docs/recovery/woodcutter-blender-v1/author.py` 原早期场景生成脚本仍缺；其依赖关系见 MAINTENANCE_MANIFEST.json。现有源场景与原 native_rig 转换可独立维护，旧 author.py 的完整从零重建工作区未恢复。其余 20 个生产 bank、33 个基础角色网格、35 类建筑的制作源未由此补包证实完整，SOURCE_MAP.json 保留未完成状态。没有制作新动作、改变原曲线、提交、推送或授予新增公开分发许可。
'''
 (dest/'README.md').write_text(readme);record('README.md','maintenance instructions and precise remaining gaps')
 manifest.update(files=list(files.values()),independentOpenVerified=True,relativeTextureClosureVerified=True,representativeNativeConversionsVerified=6,all23ClipsReexported=False,editableCopyVerified=True,parentDiningManifestSHA256=parent_sha,parentDiningSourceCount=94,sourcePackageRelocationEvidenceSHA256=sha(a.relocation),publication='local adopted-source maintenance only; no push performed')
 (dest/'MAINTENANCE_MANIFEST.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n')
 assert sha(parent)==parent_sha,'Parent 94-source manifest changed'
 for r in manifest['files']:assert sha(dest/r['target'])==r['sha256']
 report={'schema':'production-source-promotion-1','destination':dest.relative_to(ROOT).as_posix() if dest.is_relative_to(ROOT) else str(dest),'sources':6,'linkedProductionClips':23,'files':len(manifest['files']),'bytes':sum(r['bytes'] for r in manifest['files']),'parentDiningSources':94,'parentDiningManifestUnchanged':True,'parentDiningManifestSHA256':parent_sha,'manifestSHA256':sha(dest/'MAINTENANCE_MANIFEST.json'),'independentOpenVerified':True,'relativeTextureClosureVerified':True,'representativeNativeConversionsVerified':6,'wholeGameSourceComplete':False,'runtimeChanged':False,'gpuLaunched':False,'pushed':False}
 (ROOT/'Docs/validation/production-maintained-promotion.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report))
if __name__=='__main__':main()
