# 实际采用生产动作源补包：第二批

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
