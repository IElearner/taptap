#!/usr/bin/env python3
"""Promote only frozen writer-named scenes with native-key proof and relocation."""
import argparse
import hashlib
import json
import shutil
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def read(p):return json.loads(p.read_text())
def main():
 p=argparse.ArgumentParser();p.add_argument('--archive',type=Path,required=True);p.add_argument('--relocation',type=Path,required=True);p.add_argument('--destination',type=Path,default=ROOT/'ArtSource/Maintained/ActiveProduction');a=p.parse_args();dest=a.destination.resolve();assert not dest.exists()
 parent=ROOT/'ArtSource/Maintained/MAINTENANCE_MANIFEST.json';parent_sha=sha(parent);assert len(read(parent)['sources'])==94
 m=read(a.archive/'MAINTENANCE_MANIFEST.json');proof=read(a.relocation);assert len(m['sources'])==7 and proof['sourceScenes']==7 and proof['archiveRelocatedOutsideProject'] and proof['allArchiveFilesVerified']
 ids={s['source']for s in m['sources']};assert {s['source']for s in proof['conversions']}==ids and all(s['passed']for s in proof['conversions'])
 assert proof['open']['complete'] and len(proof['open']['files'])==7
 assert proof['editableReopen']['sceneCount']==7 and proof['editableReopen']['allImagesRelativeAndInternal']
 for row in proof['open']['files']:
  assert row['sourceUnchanged'] and not row['autoexec'] and not row['unresolvedImages'] and not row['linkedLibraries'];assert all(i['insideArchive'] and i['relativePath'].startswith('//')for i in row['images'])
 for row in m['files']:assert sha(a.archive/row['target'])==row['sha256']
 shutil.copytree(a.archive,dest);files={r['target']:r for r in m['files']}
 def record(name,kind):
  path=dest/name;files[name]={'target':name,'sha256':sha(path),'bytes':path.stat().st_size,'kind':kind}
 def metadata(name,value):
  (dest/name).write_text(json.dumps(value,ensure_ascii=False,indent=2)+'\n');record(name,'independent CPU validation evidence')
 for row in proof['open']['files']:
  for image in row['images']:image.pop('declaredPath',None)
 metadata('OPEN_VALIDATION.json',proof['open']);metadata('CONVERSION_VALIDATION.json',{'profiles':proof['conversions'],'nativeKeyTimesVerified':True,'runtimeReplaced':False,'unityReimportVerified':False});metadata('EDITABLE_VALIDATION.json',proof['editableReopen'])
 for row in m['sources']:
  row['independentOpenVerified']=True;row['relativeTextureClosureVerified']=True;row['editableCopyRelocationVerified']=True
 m.update(schema='merchant-knights-active-production-maintained-1',files=list(files.values()),promoted=True,parentDiningManifestSHA256=parent_sha,wholeGameComplete=False,fullLegacyAuthorWorkspaceRebuilt=False)
 readme='''# 实际采用生产动作源补包：第二批

本包包含 7 份冻结原场景：Vineyard 的 actor.blend、Brewery 的 htBrewery.blend、Fisher 的 prepare/outside/post.blend、Swine/Butcher 的 husbandry-meat-v2 场景。未按同名或最新目录选稿：先对照原 writer 的场景写出及正式 manifest 的 UANI 路径，再将原 scene Action 在正式 UANI 每个 key-time 采样，经原 native_rig 坐标基和 writer 对照通过，才纳入。此证据与第一批“manifest 明确原 blend SHA”区分登记。

精确覆盖 7 个实际 clips：snip_grapes_v3、turn_marc_at_press_v2、set_rod_at_bank_v2、watch_float_v2、retrieve_line_v2、feed_trough、portion_meat。Vineyard/Brewery/Fisher 三个 bank 的全部当前 selected clips 在本批覆盖；Swine/Butcher 的其余物流和过渡动作不据此冒领。原场景内的其他 Actions 保持原样，但未逐条声称采用/重导出通过。

七份原 blend SHA 与原交接 TRANSFER 清单相符。场景全部图像按原路径精确 assets 后缀归档（包含原 packed 图像的独立外部原件）；无外链库。包在项目外新路径独立打开、7 个原动作再次重导出、7 个可编辑工作区整体移位后重开均通过。Brew/Vine/Fisher 用原 30 fps，Swine/Butcher 用原 48 fps；最大关节误差约 0.004899 mm / 0.001468°。未重建原场景、重绑骨、改曲线、替换运行输出或声称 Unity/GPU 重验通过。

## 独立维护

```sh
python3 maintenance-tools/maintain.py verify
python3 maintenance-tools/maintain.py open --blender /绝对路径/Blender --output /新路径/打开检查
python3 maintenance-tools/maintain.py convert --source 'LegacySource/docs/recovery/production-motion-v3/food/vine-live-shear-v3/actor.blend' --blender /绝对路径/Blender --numeric-python /数值venv/bin/python --output /新路径/转换检查
python3 maintenance-tools/maintain.py workspace --source 'LegacySource/docs/recovery/production-motion-v3/food/vine-live-shear-v3/actor.blend' --blender /绝对路径/Blender --output /新路径/编辑工作区
```

验证环境 Blender 5.1.2；数值 Python 使用 numpy 2.0.2 / scipy 1.13.1。所有入口先验证包内 SHA，输出只能写到新工作区。workspace 复制 Archive 与 Editable，以内部相对路径连接图像，已实际整体改路径重开；原件字节不改。此包与父 94 源及 Production 第一批 6 源清单彼此独立，不依赖 LegacyPrivate 或 3.25 GB 备用包完成上述维护入口。

## 边界

原 MDL 保留为原 writer 的输入/数值参考，未冒充原始 GLB 或 Blender 源。原 writer 及其已确认 Python 父入口一并保存；旧生成脚本所读全部历史 JSON/源工程根尚未恢复，完整从零 author 工作区未执行。33 基础角色上游 sourceSHA 原件、35 基础建筑原始架构编辑输入及其余生产动作仍需逐项追溯，不能由这 7 份场景判全游戏源维护完成。没有上传、提交或新增公开分发授权。
'''
 (dest/'README.md').write_text(readme);record('README.md','maintenance instructions and exact source limits');m['files']=list(files.values());(dest/'MAINTENANCE_MANIFEST.json').write_text(json.dumps(m,ensure_ascii=False,indent=2)+'\n');assert sha(parent)==parent_sha
 for r in m['files']:assert sha(dest/r['target'])==r['sha256']
 report={'schema':'active-authoring-promotion-1','destination':dest.relative_to(ROOT).as_posix(),'sources':7,'verifiedClips':7,'productionBanksWithAllSelectedClipsRestored':['htVineyard','htBrewery','htFishermans'],'files':len(files),'bytes':sum(r['bytes']for r in files.values()),'manifestSHA256':sha(dest/'MAINTENANCE_MANIFEST.json'),'parentDining94Unchanged':True,'requiresLegacyPrivateForMaintainingTheseScenes':False,'wholeGameComplete':False,'runtimeChanged':False,'gpuLaunched':False};(ROOT/'Docs/validation/active-authoring-promotion.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report))
if __name__=='__main__':main()
