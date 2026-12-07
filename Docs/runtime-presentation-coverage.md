# 冻结原版完整运行链对照

进行中，非验收通过。原版基线为 v1.2.29 / 20261206.02。所有已有 UI、动作、交互和底层功能保持一致，只允许重构和性能优化。

| 原版入口或阶段 | Unity 当前状态 | 必须补齐或复验 |
| --- | --- | --- |
| sim.Game / NativeSession | 原 Lua 5.4.8；Editor/Mac/WebGL 局部对照通过 | 全流程、模式、长期经营和存档继续运行 |
| game.Frontend / Style / Art | 原脚本与素材；桌面、横屏、竖屏截图 | 全菜单、字体/换行、输入和原引擎对照 |
| game.Interface / Minimap / UnitThoughts | 25 个原有效字面回调、选址/路网预览、小地图 Render 和真实头顶投影已接 | 全部实际 UI 操作及多分辨率复验 |
| Scene.pose → renderActors 距离累计 | 发现漏接，已按原场景补入，等待画面复验 | 实际足部运动、转向、楼梯、暂停和恢复 |
| SkinnedActors.Update → 骨骼采样 | 原 clip、时间选择、层遮罩、原 Urho 排序/顺序淡变；725 条原 C++ 轨迹对照通过 | 最新 Unity 淡变、坐站/就餐、骑乘及逐职业实际接触检查 |
| SkinnedActors.Attach | 原 worker/cargo/rest/dining、correction/grip/scale、共享餐具归属已接；实际骨后弓弦/鱼线已接 | 全职业/军事/餐饮实际画面复验 |
| ProductionMotion.ApplyInterior | 发现漏掉家具替换，已补入导入器，等待复验 | htBakery / htStoneWorks 原始替换模型、槽位和接触画面 |
| ProductionMotion.UpdateWorkpiece | 原曲线/工件/形变已接，面团局部录像已复验 | 其他生产阶段完整画面 |
| ProductionMotion.UpdateTools | 原工具逐帧模型替换和恢复已接 | 各 bank 实际运行画面 |
| ProductionObjectMotion.Update / Phase | 原 SDK 图记录与 Unity 对应节点复用已接；倒粉/收料/包装 isolated 与 live Lua 通过 | 正常玩家运行中的实际倒料、包装及物权完整链 |
| ProductionMachineMotion.Apply | 原 Buildings.Animate、机器 Apply 及远景机器姿态已接 | 近远景和机器/工具接触画面 |
| CropEffects / ProductionEffects | 原 Create/Update 接于 Unity 最终骨骼/工具之后；12 模型已生成；孤立原水滴/碎屑/针线 Lua 通过 | 最新 Unity 测试及真实农事/生产接触画面 |
| MoneyHouseVisual.Attach | 未完成 | 钱庄现有展示挂接 |
| Buildings.Update | 原配方详情、门叶/机器、6座位/床铺/动物/库存/餐具原链已接；room isolated Editor 通过 | 最新统一运行及室内、施工、全部动作完整画面 |
| Environment / HeightView / KamStoneRoad | 地形/道路、矿层/桥/施工、树/树桩、麦田/葡萄/田床已接；原环境近远 SetDetail 同节点切换已接 | 草丛、树冠遮挡、环境 LOD 实际复验及原灯光/雨雾链 |
| ViewResources / VisualQuality / DistantActors | 原选择/Request/Pump/ReadyPose、Unity 实际资源完成门槛、14,398 静态姿态模型、持物归属和双向替换已接；原 renderLongEdge/原生分辨率已接 | 最新实际异步/GPU/玩家测试、原几何 LOD1 距离及性能 |

Scene.lua 的 SceneDrawableUpdateFinished 顺序必须完整保留：Skinned.Attach → Workpiece → Tools → ObjectMotion → MachineMotion → CropEffects → ProductionEffects → MoneyHouse.Attach。还需继续核对完整源文件的其他有效入口；此表不是封闭清单。

首轮 baker-source-motion.mp4、carrier-source-motion.mp4 因穿模和静止步态属于失败证据，新修复录像须分开保存。整体迁移未完成，局部测试不能代替完整画面和操作验收。

2026-12-08 整合：完整 Lua 原资源队列从远景转近景通过，显示读取前后权威 world/actors/cargo 精确不变。最新 Editor 全套正在运行；已有53/53历史整合与7/7局部通过不代表当前所有改动通过。首次真实玩家360帧有普通蒙皮运动，但进程137退出且未完成独立状态比较，明确保留为失败尝试。当前继续补灯光/钱庄和完整运行复验，未推送远端。
