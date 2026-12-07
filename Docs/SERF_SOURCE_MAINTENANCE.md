# Serf正式全身就餐源：独立打开与重导出验证

本项使用当前正式采用的 `docs/recovery/serf-dining-grip-v1/authoring/utSerf-dine-final.blend`，仅操作隔离副本。没有修改原场景、原纹理、正式UANI、现有ArtSource或Unity工程，没有启动Unity或执行旧发布脚本。

## 证据结果

冻结运行选择目录的 `actors/mobile/utSerf/clips/dine_repaired` 明确把该源关联到 `tripo-cast-v1/serf-dining-grip-v1/utSerf/dine.ani`，正式动画SHA256为 `06a77a3ff63d778d8cb1dd370809a757a2c40c4b1ccc3e782668c390d615ac2c`。该源由多个实际角色选择项共享，不是按历史文件名猜选。

Blender **5.1.2** 在 `--factory-startup --disable-autoexec` 下重新打开复制源：22对象、5网格、69根场景骨（含控制器）、完整 `dine` 动作，时间帧1–91、15fps、6秒；没有外链Blender库。程序没有保存场景，打开前后源文件SHA256保持一致。

第一次独立打开准确暴露了静态归档遗漏：`ServedFood.png`、`WorkshopColor.png`、`WorkshopNormal.png` 三份文件缺失，因材质复用表现为五个未解析image datablock。按场景保存的相对路径，从交接清单哈希一致的原件复制到隔离 `assets/` 后，全部8份纹理文件、11个image datablock均解析到隔离目录内部。没有改纹理路径、替换贴图或修改 `.blend`。

重新打开后以181个正式导出时点读取约束求值后的完整姿态，对原运行模型的55根骨进行原坐标转换，再调用**原 `native_rig.py` 的 UANI writer/reader/sampler** 导出并回读：

| 对照 | 最大关节位置误差 | 最大关节角误差 |
| --- | --- | --- |
| 重新打开场景 vs 正式动画 | 0.0006241 mm | 0.0007608° |
| 重导出动画 vs 正式动画 | 0.0006035 mm | 0.0007303° |
| 重导出回读 vs 重新打开场景 | 0.0005417 mm | 0.0002041° |

检查沿用原 `verify_release.py` 的阈值：位置小于0.1mm、角度小于0.01°。全部通过。导出动画SHA256为 `0a5b064b42fe4f2ec2339599dd08c372b75ab0ff4a2379df366315f31ccd7c16`，**与正式原动画不是逐字节相同**；两份均保留，正式输出没有被替换。

把维护目录复制到新位置后，只使用目录内场景、纹理、运行对照输入、原native helper和维护工具重新打开/导出，结果再次通过，导出哈希与第一次一致。该复验不读取BackupBundle/Handoff/原资产目录；仍需要外部已安装的Blender和Python数值环境。

## 原导出入口的真实边界

原 `author.py` 会从原运行模型重建新场景，再运行 `bake()`；不能直接把它当作“打开现有可编辑源后导出”的安全入口，本次没有执行它。

原 `verify_release.py` 设计上就是检查重新打开场景与正式UANI的对应，使用相同的坐标变换和181时点。但它要求当前资料未保留的 `serf-dining-grip-v1/actions.json`，并要求Blender内的SciPy。当前Blender自带Python3.13没有SciPy。新入口采用当前冻结catalog中的原始clip记录，原helper从独立交接小包核验SHA256后复制；Blender只求值姿态矩阵，已有独立numeric-oracle环境（NumPy2.0.2、SciPy1.13.1）执行原reader/writer和数学检查。没有伪造旧actions文件，也没有运行重建场景的author代码。

本例因此具备“明确采用源 → 独立打开且依赖完整 → 从已打开姿态重导出 → 原格式读取对照 → 目录搬迁后复验”的可重复局部维护流程。它不是全游戏制作源覆盖、Unity重新导入、局内接触/画面或所有中间相位视觉验收；其他职业、生产工作物与正式生产候选链仍需逐项完成。

## 重复运行

从已恢复原件建立并验证一个全新隔离目录：

```sh
python3 Tools/delivery_serf_maintenance.py
```

默认使用 `~/Applications/Blender 5.1.app/Contents/MacOS/Blender`；当前 `../Toolchain/bin/blender` 指向4.5.17，不满足此项版本锁。可通过 `--blender /绝对路径/Blender` 指定5.1.2。结果报告中的 `sandbox` 字段就是独立维护目录。

已有维护目录可整体复制到另一位置后运行其中的工具，无需原资料包：

```sh
python3 /维护目录/maintenance-tools/delivery_serf_offline.py /维护目录 \
  --blender "/绝对路径/Blender 5.1.app/Contents/MacOS/Blender" \
  --numeric-python "/绝对路径/Toolchain/numeric-oracle/bin/python"
```

副本自带 `MAINTENANCE_MANIFEST.json`，执行前逐份验证场景、纹理、原对照输入、helper及维护工具哈希。产生的 `exported/dine.ani` 与矩阵/日志只写在该隔离目录内。该验证入口针对未修改的正式源基线；将来授权修改后应建立新的源/输出清单及相应验收，不能通过关闭哈希检查来冒充原版验证。

主要证据：`Docs/validation/delivery-serf-maintenance.json`（源、工具、全部输入哈希、纹理依赖、打开与重导出结果）、`delivery-serf-relocated-roundtrip.json`（搬迁独立复验）；首次暴露纹理缺件的只读打开结果另存 `delivery-serf-blend-open.json`。
