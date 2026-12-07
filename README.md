# 商人与骑士 新生 完整资料包下载

这是约3.25GB的原始迁移备用资料包，不是游戏主分支。包含运行资源、632份Blender文件和测试资料。

本轮仅迁移Unity及优化代码，动作、交互和美术不变。原文件供未来修改，不需要重新制作。

[下载自动下载与合并脚本](https://raw.githubusercontent.com/IElearner/taptap/handoff-assets/download-assets.py)

使用Python3.9或以上和curl运行：

```sh
python3 download-assets.py --destination "/实际路径/游戏开发/商人与骑士·新生/Downloads"
```

脚本支持分段续传，验证每段SHA256、自动合并、验证完整原包；默认成功后仅删除临时分段。
完整SHA256：`91cd2469a546aa1e6f4ae65bce102f20ad6c7b8ef1f15db342e360fc316b17e9`。

为避免版本管理额外拉取资料分支，代码工程只克隆main：

```sh
git clone --single-branch --branch main --no-tags https://github.com/IElearner/taptap.git Game
```
