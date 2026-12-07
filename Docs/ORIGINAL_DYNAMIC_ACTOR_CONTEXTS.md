# 原动态 actor 定义与动画资源闭包

矩阵实拍在 Sawmill bench 交接触发 `Missing adopted animation .../bench_wtTimber_placeMaterial_1.ani`。这是原有效调用：`NativeInterior.queue(prepare/finish) → addBench → ProductionMotion.Bench`（读取当前 InteractionBank），`Scene.pose` 保留 transferSlot 并把 collectOutput 映射为 take，`Skinned.InteractionDefinition` 因 Sawmill transferSlot/carry/take/put/place 切回原通用 Carpenter rig + 原 InteractionBank。此前导出仅评估 `Skinned.Definition(role,building)`，遗漏了这一步；不能按单个文件名补漏或把历史 ANI 全目录并入。

`Tools/delivery_actor_contexts.lua` 直接调用原 InteractionDefinition/Bench/Choose/SlotClip/CarryClip，对当前 Catalog 中存在的建筑和 recipe 枚举 bench、placeFromInput、input/output/bench slot take/put、putFromBench、carry walk/idle，以及 dining definition 分支。输入/输出 ware 来自对应当前 recipe，记录实际原 selector 所选 clip/file/model。仅存储原函数返回的不同定义，并保留首次选中该定义的 selectionPose；不创建/改变权威世界，不自造动作或网格。

当前得到 1,275 个上下文、2 个不同的动态定义（同属 Sawmill 通用 Carpenter），Town 文件闭包 4,403→4,442，新增 39 个原 ANI、6,205,353 bytes。Far 原 `DistantActors.Update` 同样先调用 InteractionDefinition，因此静态 frame 闭包也补齐：新增 507 个原 pose MDL、29,516,526 bytes；总 14,905 模型，仍 83 个带附加网格 LOD。Near ReadyPose 元数据包含全部 2,142 ANI。均按原冻结 inventory SHA 校验；无目录 glob 或历史候选猜测。

## 准备与 root 整合

仅规划，不写 Assets：

```sh
lua Tools/export_legacy_catalog.lua ../LegacyPrivate/LegacyPublish \
  ../LegacyPrivate/BackupBundle/LegacySource/tests/campaign-v1/json.lua \
  .local-fixtures/runtime-catalog.json
python3 Tools/audit_runtime_catalog.py
python3 Tools/prepare_town_assets.py --plan-only
python3 Tools/prepare_distant_actor_assets.py
python3 Tools/prepare_production_object_assets.py
python3 Tools/prepare_actor_readiness_assets.py --town-manifest .local-fixtures/town-assets.interaction-preview.json
python3 Tools/delivery_actor_interaction_check.py
```

`--plan-only` 把 Town 结果写到 `.local-fixtures/town-assets.interaction-preview.json`；报告 `delivery-actor-interaction-adoption.json` 列出新增文件、原 SHA 和精确选中上下文。已有完整 42 步默认流程仍按 export→audit→Town→objects→distant→ready 顺序，已纳入新 helper 的必需输入检查。

root 释放 Assets 后，Town 不加 `--plan-only` 进行原样 stage，随后 objects/distant/readiness 各加 `--stage`，再 `PrepareTownCatalog.Run`。Editor 现有 schema 读取全部 `.files` 中 ANI，无需手写单个路径或更改 actor 选择规则；新增模型/骨骼/材质也由同闭包导入。Root 统一进行 Editor/Player/矩阵重拍，本轮只做 CPU/原字段验证，不能把资源闭包通过写作动画视觉验收通过。

## 相关已知 fixture 边界

矩阵的全持工具输入此前是受控“processing 已取齐工具”context：原 NativeInterior.tools 先逐件取齐，Hydrate 已提交 processing 也标记全部 toolStations held；实际 Scene 从 nativeActor 读取 toolsHeld/activeTool。矩阵人工 activeTool=1 不是原 nativeActor 值，原 work step 无 index、activeTool 实为 nil（Skinned 仅在选择 fallback tool 时用 or1）。该 fixture 尚须改为直接复用原 Hydrate/Scene 字段并标记来源；不能据旧输入把 held/contact 当正式玩法验收。本文不改正在拍摄的数据。

矩阵第一次捕帧漏预载 Animation layer 资源，导致大量 phase 图片相同，Root 已记录失败并修复 harness。旧 PNG 不构成通过证据；重拍结果另行审阅。
