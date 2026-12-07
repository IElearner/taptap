# 资源与代码来源

历史像素美术、静态定义和绘制依赖查询库来自用户拥有的《商人与骑士·复现版》项目 a3d83baa-4762-47fb-a2fa-138bab7010c9，提交 36c4e474afe53926ae3cf5558c2baf44e36fae22，原 LICENSE 为 AGPL-3.0。原样归档在 art-archives/early-pixel-36c4e474/。

活动副本 scripts/art/ 将 assets/art/ 引用改为资源根 art/；Renderer 接入 reborn.RenderLayout 并允许测试总览缩放。新项目独立规则位于 scripts/reborn/，不调用旧 sim.Game 或旧入口。必要的 sim/ 查询库保留来源，但不作为本项目仿真控制器运行。

UrhoX 引擎及 urhox-libs 由 TapTap Maker SDK 提供，不打入本项目源码包。

Unity migration dependency: Lua 5.4.8, Copyright 1994–2025 Lua.org, PUC-Rio, MIT license. Unmodified interpreter sources and full permission text are retained in Assets/Game/Plugins/WebGL/Lua54/lua.h. Only the project-owned narrow C ABI wrapper is AGPL-3.0-only. Source archive and per-file hashes: Docs/lua54-source.json.
