# 原生 MKP1 编码器

稳定源码 `Tools/delivery_presentation_binary_native.h`，root 交接暂存为 `.local-evidence/presentation-binary-native-staging/Plugin/mk_presentation_binary.h`。在既有 wrapper 的 Lua headers 之后 include，保持 NULL guard：

```c
if (state) {
    luaL_openlibs(state);
    mk_install_presentation_binary(state);
}
```

只注册 Lua 全局 `__mk_binary_encode`；导出的 create/close/eval 长度 ABI 不变。`delivery_presentation_binary.lua` 的 Encode 自动检测该函数，CLI/旧插件则调用 EncodeLua，原保存与冻结源码不改。Lua userdata 以 5.4 `lua_toclose`/`__close` 负责 output/key buffers，错误/元方法 longjump 也立即清理，`__gc` 幂等兜底；没有跨帧保留 C buffer。节点/大小/深度/key/UTF8/有限数等限制与 MKP1 相同，键按整数优先、UTF8 raw bytes 排序；非普通 `__pairs`/`__index` 行为也有匹配验证。

```sh
python3 Tools/delivery_presentation_binary_native_check.py
```

脚本仅在 ignored staging 编译独立测试插件，不写 Assets/Plugins、不启动 Unity/GPU。7 个真实/边界语料 C/Lua/C# 输出逐 byte 相同；16 种 validation/metamethod 错误、8 个分配故障注入点（其中5点触发实际分配失败）后 C 临时分配均为 0。debug allocator/stats 只在测试宏 `MKPB_TEST_STATS` 下启用，正式编译不注册测试入口。原 300 人 production-live 测试帧 689,022 bytes，纯 Lua 28.57ms→C 2.54ms（独立 VM CPU，非 Player FPS）。报告 `delivery-presentation-binary-native.json`；ARM64 真正执行通过，WebGL 仍需 root 的平台构建验证。
