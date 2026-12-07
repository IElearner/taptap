# 冻结原版完整运行链对照

进行中，非验收通过。原版基线为 v1.2.29 / 20261206.02。所有已有 UI、动作、交互和底层功能保持一致，只允许重构和性能优化。

| 原版入口或阶段 | Unity 当前状态 | 必须补齐或复验 |
| --- | --- | --- |
| sim.Game / NativeSession | 原 Lua 5.4.8；Editor/Mac/WebGL 局部对照通过 | 全流程、模式、长期经营和存档继续运行 |
| game.Frontend / Style / Art | 原脚本与素材；桌面、横屏、竖屏截图 | 全菜单、字体/换行、输入和原引擎对照 |
| game.Interface / Minimap / UnitThoughts | 管理面板原脚本；暂停/速度/保存单项通过 | 全部回调、选址、小地图绘制、需求气泡及完整交互 |
| Scene.pose → renderActors 距离累计 | 发现漏接，已按原场景补入，等待画面复验 | 实际足部运动、转向、楼梯、暂停和恢复 |
| SkinnedActors.Update → 骨骼采样 | 原 clip、时间选择、层遮罩和骨架已接 | 混合、坐站/就餐、骑乘及逐职业接触检查 |
| SkinnedActors.Attach | worker/cargo 选择体原文抽取；原 correction/grip/scale 已接 | 军事装备、餐具、弓弦、鱼线、停放与物权衔接 |
| ProductionMotion.ApplyInterior | 发现漏掉家具替换，已补入导入器，等待复验 | htBakery / htStoneWorks 原始替换模型、槽位和接触画面 |
| ProductionMotion.UpdateWorkpiece | 未完成 | 原料/成品阶段、面团形变等原曲线 |
| ProductionMotion.UpdateTools | 未完成 | 原工具逐帧模型替换和恢复 |
| ProductionObjectMotion.Update / Phase | 未完成 | 倒料、接料、包装、物权切换和既有工件 |
| ProductionMachineMotion.Apply | 未完成 | 机器与演员同相位驱动 |
| CropEffects / ProductionEffects | 未完成 | 已采用的农事/生产效果 |
| MoneyHouseVisual.Attach | 未完成 | 钱庄现有展示挂接 |
| Buildings.Update | 主场景以外观为主；录像检查采用详细预制体 | 正式内部视角、切顶、门、施工、库存、工位、用餐完整实时更新 |
| Environment / HeightView / KamStoneRoad | 地形/道路、树/树桩、八阶段麦田/葡萄、田地地面已接 | 地质矿层、桥和道路施工、草丛、树冠遮挡与 LOD |
| ViewResources / VisualQuality / DistantActors | 按需地址加载已有；完整调度未完成 | 保持功能和细节的加载、距离表现、替换与性能 |

Scene.lua 的 SceneDrawableUpdateFinished 顺序必须完整保留：Skinned.Attach → Workpiece → Tools → ObjectMotion → MachineMotion → CropEffects → ProductionEffects → MoneyHouse.Attach。还需继续核对完整源文件的其他有效入口；此表不是封闭清单。

首轮 baker-source-motion.mp4、carrier-source-motion.mp4 因穿模和静止步态属于失败证据，新修复录像须分开保存。整体迁移未完成，局部测试不能代替完整画面和操作验收。
