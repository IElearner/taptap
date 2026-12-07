# 原 UI 的内部二进制传输

`Tools/frontend_adapter.lua` 保持原 UI 回调、组件树、动作队列与存档协程，只给 `Snapshot` 增加可选 MKP1 输出。`LuaFrontend` 默认继续使用 JSON；TownSession 的共享 VM 在配置原展示传输后启用二进制。没有裁字段、改布局、跳过回调或降低刷新频率。

`writeRequest` 始终走原 Codec JSON。正式 300 人原存档已经达到约 119 MB，不能受展示传输 64 MB/字符串 8 MB 限制。原双代保存、恢复协程、错误对话框与失败后保留原件的行为不变。

实测回归见 `validation/ui-binary-transport-integration.json`：菜单/经营界面/正常和拒绝写入在 JSON 与二进制下合计 8/8；实际相同组件树跨多分辨率、种子/难度/质量回调与存档协程逐字段、Int64/Double 位对照通过。与新的解码器/真实 300 人 Native 表一同执行的 10 项 Editor 回归也全过。Player 帧耗时必须另测，不能将测试通过当作性能通过。
