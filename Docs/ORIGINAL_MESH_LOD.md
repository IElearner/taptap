# 原版静态角色组的网格 LOD

原 `DistantActors` 的 `StaticModelGroup` 同时有两层降级：已采用的静态 pose frame，以及每个 MDL 内的原网格 LOD。本项只恢复后一层；不烘焙骨骼、不生成替代网格。

当前冻结选择里有 83 个双级 MDL、85 组双级几何，LOD1 阈值全部为 75。Unity 已导入全部原网格，但旧 `TownDistantActorView.Model` 只选 activeSelf 的 LOD0。原引擎按整组启用节点的、变换后的 **MDL 全局包围盒** 并集选级；不是逐人选择，也不能按 GPU 每 1023 实例的批次分别选择。启用但零缩放的节点仍纳入并集，绘制时可略过其零面积三角形。

原 `Camera.GetLodDistance(distance, scale, bias)` 的分母为 `max(cameraLodBias * bias * scale * zoom, 1e-6)`；`scale = bbox.Size dot (1/3, 1/3, 1/3)`。正交分子为原相机完整 `orthoSize`，即 Unity `2 * orthographicSize`；透视分子才是相机到并集中心的距离。原 Scene 固定正交，相机/组 bias 与 zoom 默认均为 1。等于下一等级阈值时仍保留上一等级，严格超过才降级。

本机官方原 UrhoX arm64 可执行文件 SHA256 `470e7e6b9e1c9d0afc42f3509195e54ccfec2be9be8131e36a42cd1718cf5e31` 的相关函数已只读反汇编核对，独立数值/地址证据见审计报告。`CalculateLodLevels(-1)` 中的 -1 表示正常阈值选择，负参数分支没有给等级减一。原调用并未设置强制 LOD。

真实 300 人审阅档按原 Distant 模块强制全部远景投影，得到 92 组/452 实例；这用于资源覆盖，不代表原 Quality 会同时显示全部远景。20 组用到多 LOD：全视野跨度 5.5/6 时不降级，14 时 2 个单例组降级，28 至 250 时 4 个单例组降级。后者在这 20 组中省 6,275 / 326,174 三角形（约 1.92%），不是整帧/全部职业的性能百分比。83 个独立源几何各计一次时，三角形 187,419 → 44,298。

## 准备与整合

所有 C# 原稿位于 `Tools/delivery_mesh_lod_*.cs`，只暂存到 `.local-evidence/mesh-lod-staging`，不修改正在测试的 Assets：

```sh
python3 Tools/prepare_distant_actor_assets.py
python3 Tools/delivery_mesh_lod_audit.py --census
python3 Tools/delivery_mesh_lod_stage.py
python3 Tools/delivery_mesh_lod_cpu_compile.py
```

root 释放 Assets 后，将 staging 对应的 Runtime/Editor/Tests 文件整合。未更改 MDL importer 版本：准备脚本直接解析原 MDL 全局 bounds，只把这 83 条放入 `distant-actor-assets.json.meshLodBounds`，独立 catalog 保存这些 bounds。现 `SourceLodRenderers/SourceLodDistances` 提供原几何和阈值。不得用 `Mesh.RecalculateBounds` 替代。

随后 root 执行 `python3 Tools/prepare_distant_actor_assets.py --stage`，由原 `PrepareTownCatalog.Run` 调用 `PrepareDistantActorCatalog.Run` 重建 catalog。catalog `MeshLodSchema=1` 控制失效；不触发 14k MDL 全量重新导入。重建 catalog 时，对 deterministic prefab 路径同时核对现 prefab 与当前实际源的 provenance SHA、直接源 prefab 链接、仅根节点名称/身份变换覆盖；合格则复用，任何几何/渲染/来源覆盖或源 SHA 不符才重新生成。日志输出 reusedModels/rebuiltModels，避免因新增 bounds 改变 manifest 而无差别重存 14,398 个 prefab。绑定视图后加一行：

```csharp
distantView.LodCamera = sceneCamera;
```

显式 `DrawForCamera(camera)` 优先使用传入相机；正常 LateUpdate 使用绑定的原场景相机。`PrepareForCamera(camera)` 仅执行 CPU 选择，`SelectedLod(groupKey, geometrySlot)` 和 `TrianglesLastCamera` 供回归检查，不调用 GPU。

新增 4 项 Editor 测试覆盖严格阈值、全跨度、相机距离对正交无影响、原组包围盒/零缩放归组、83 原 bounds 与真实 MDL 核对、真实 whetstone 双 LOD 在单例/共享大组间回切。独立 CPU 编译已通过；本轮未启动 Unity、未执行 Editor 测试或 GPU 画面验收。后续 root 统一运行 `MerchantKnights.Tests.OriginalMeshLodTests`，并复验既有 Distant Camera.Render 回归与正式 Player。
