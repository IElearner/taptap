#!/usr/bin/env python3
"""Install a clearly labelled derived workspace; never changes adopted assets."""
import argparse
import hashlib
import json
import shutil
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def read(p):return json.loads(p.read_text())
def main():
 p=argparse.ArgumentParser();p.add_argument('--validation',type=Path,default=ROOT/'Docs/validation/derived-editable-validation.json');p.add_argument('--destination',type=Path,default=ROOT/'ArtSource/Maintained/DerivedEditable');a=p.parse_args();proof=read(a.validation);dest=a.destination.resolve();assert not dest.exists()
 assert proof['copiedAndRelocatedOutsideProject']and proof['relocatedOpen']['allRelativeDependenciesResolved']and proof['topologyChangeRejectedWithoutCandidate']and proof['editableMaterialXmlProof']['exportedEditedXmlExact']
 source=Path(proof['workspaceRoot'])/'RelocatedPackage';m=read(source/'MAINTENANCE_MANIFEST.json');parent=ROOT/'ArtSource/Maintained/MAINTENANCE_MANIFEST.json';old=sha(parent)
 for r in proof['representatives']:
  assert r['roundtrip']['unchangedModelByteExact']and all(x['byteExact']for x in r['roundtrip']['materials'])and r['edit-proof']['positionEdits']==1 and r['isolatedEditOnlyPositionAndBoundsBytes']
  if'roundtripAnimation'in r:assert r['roundtripAnimation']['passed']
 for r in m['files']:assert sha(source/r['target'])==r['sha256']
 shutil.copytree(source,dest,ignore=shutil.ignore_patterns('__pycache__','*.log'));files={r['target']:r for r in m['files']}
 def record(name,kind):
  path=dest/name;files[name]={'target':name,'sha256':sha(path),'bytes':path.stat().st_size,'kind':kind}
 proof.pop('workspaceRoot',None);(dest/'VALIDATION.json').write_text(json.dumps(proof,ensure_ascii=False,indent=2)+'\n');record('VALIDATION.json','CPU-only original-Urho numerical/byte-exact and edit/relocation evidence')
 (dest/'requirements-numeric.txt').write_text('numpy==2.0.2\nscipy==1.13.1\n');record('requirements-numeric.txt','tested optional numeric-reference environment')
 readme='''# Derived-editable：由已验证原 Urho 输入转换的维护工作区

**本目录不是找回的原 Tripo/Blender 制作源。** 原始上游来源缺口仍在 AdoptionMap 登记。本目录从原 Urho MDL/UANI/XML/图像直接转换，未读取 Unity Mesh；派生 `.blend` 的 Scene 自定义属性也写明 DERIVED_EDITABLE_FROM_VERIFIED_ORIGINAL_URHO。不会自动替换当前游戏资产。

## 当前可运行代表

- `actor-utSerf`：原 55 骨角色、原 skin weights / inverse-bind / 碰撞元数据，及原 idle / carrier walk 动作。
- `building-inn-structure`：实际采用旅馆原 Structure 静态建筑件；不是整套 35 建筑已恢复。
- `tool-shears`：原 4 材质剪刀工具网格；不是重做几何或新动画。

`Original/assets/` 保存 27 个冻结 SHA 原输入和依赖。`Editable/` 是明确派生的可编辑场景、原材质 XML 的编辑副本；可以整体移动。所有图像都是包内相对路径。Blender 中的材质节点只是 XML 的编辑预览，原 Urho XML 才是引擎材质合同，不能将 Principled 外观当成原游戏着色器验收。

## 日常修改

先复制为一个新的工作区（不需要 LegacyPrivate 或 3.25 GB 包）：

```sh
python3 maintenance-tools/native_editable_maintain.py verify
python3 maintenance-tools/native_editable_maintain.py workspace --output /新路径/美术工作区
```

在新工作区用 Blender 打开 `Editable/*.blend`。当前支持 Edit Mode 移动现有顶点、修改同一原顶点一致的 UV；也可编辑 `Editable/Materials/` 下的原引擎 XML 参数。对象 Transform、拓扑增删、拆 UV 顶点、骨架重绑、skin weights、shape keys 和新拓扑 modifier 尚无对应导出器，会明确拒绝。原法线/切线字节保留；为编辑后几何重新生成法线/切线仍需后续适配，不能称全功能 Blender exporter。

导出只写新候选目录，不覆盖原输入或游戏资产：

```sh
python3 maintenance-tools/native_editable_maintain.py export --id tool-shears --blender /绝对路径/Blender --output /新路径/候选输出
python3 maintenance-tools/native_editable_maintain.py export --id actor-utSerf --blender /绝对路径/Blender --numeric-python /数值venv/bin/python --output /新路径/角色候选
```

角色导出保留原 UANI track 名、channels、时长与 key-time 网格；通过原 native_rig 对照的数值报告会记录差异。`export` 允许未来有意修改动作后的候选差异；`roundtrip` 则要求与原参考对照通过。当前游戏未采用任何修改后的候选。材质 XML 输出与编辑副本逐字节相同，未把 Blender 着色节点擅自反推为另一套引擎参数。

测试环境 Blender 5.1.2 / numpy 2.0.2 / scipy 1.13.1。模型原封往返 MDL 字节完全相同，原材质 XML 字节相同；原 idle/walk 每个 key-time 骨骼数值对照通过。三类各做过隔离的单顶点编辑，回写只变原位置通道和全局 bounds；材质编辑副本导出、拓扑不支持的拒绝、整体移位后重新打开均已 CPU 验证。`VALIDATION.json` 提供精确数据。未启动 GPU，未做 Unity 重导入/画面验收，未把上游来源缺失涂成已恢复。

`verify` 校验原输入、转换工具和规范；Editable 是可修改工作区，其初始派生 SHA 单独列在 manifest.derivedWorkspaces 中，不冒充原件 SHA。创建/导出不依赖 Unity、原备用包或账户服务。未提交或推送。
'''
 (dest/'README.md').write_text(readme);record('README.md','explicit derived-source origin, maintenance entry and current limits')
 derived=[]
 for path in sorted((dest/'Editable').rglob('*')):
  if path.is_file():derived.append({'target':path.relative_to(dest).as_posix(),'initialSHA256':sha(path),'bytes':path.stat().st_size,'origin':'DERIVED_EDITABLE_OR_EDITABLE_XML_COPY_NOT_RECOVERED_ORIGINAL_SOURCE','mutableWorkspace':True})
 m.update(files=list(files.values()),derivedWorkspaces=derived,validationPending=False,representativeRawModelRoundtripsByteExact=3,representativeAnimationNativeReferencePassed=2,relocatedIndependentOpenVerified=True,isolatedVertexAndMaterialEditsVerified=True,topologyUnsupportedChangeRejected=True,parentOriginal94ManifestSHA256=old,wholeGameSourceComplete=False)
 (dest/'MAINTENANCE_MANIFEST.json').write_text(json.dumps(m,ensure_ascii=False,indent=2)+'\n');assert sha(parent)==old
 report={'schema':'derived-editable-promotion-1','destination':dest.relative_to(ROOT).as_posix(),'origin':m['origin'],'originalAuthoringSourcesRecovered':False,'originalInputFiles':27,'immutableFiles':len(files),'derivedEditableScenes':3,'editableWorkspaceFiles':len(derived),'runtimeAssetsChanged':False,'original94ManifestUnchanged':True,'requiresLegacyPrivateForMaintenance':False,'all33RolesOr35BuildingsConverted':False,'gpuLaunched':False,'manifestSHA256':sha(dest/'MAINTENANCE_MANIFEST.json')};(ROOT/'Docs/validation/derived-editable-promotion.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(report))
if __name__=='__main__':main()
