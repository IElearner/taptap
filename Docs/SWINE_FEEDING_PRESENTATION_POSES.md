# 猪进食展示姿态与有限验证

本表是用户授权的纯展示避木修正候选，保留实际采用六个猪部件的原顶点和年龄尺寸；不是宣称这些角度逐字来自原 `PenAnimals.Update`。未修改资产、权威世界、actors/cargo、消耗、年龄或 feedingPig。

```sh
python3 Tools/delivery_swine_feeding_search.py --verify-solutions
python3 Tools/delivery_swine_feeding_transition.py
python3 Tools/delivery_swine_headnod_check.py
```

## 单姿态与远景

所有近景 root 的 Z=-.8、yaw=-90°，scale=.93+.085*age。角度为度，位置为建筑局部米；原 prefab 子节点位置保留。

| age | rootX | rootY | rootPitch | Head | Front legs | Hind legs |
|---|---:|---:|---:|---:|---:|---:|
| 0 | -1.9124066954 | .3240633281 | -42 | 10 | 42 | 12 |
| 1 | -1.8137348950 | .2912116515 | -34 | 0 | 34 | 34 |
| 2 | -1.7145432408 | .2424455178 | -26 | -15 | 26 | 26 |
| 3 | -1.5688178877 | .1878724318 | -18 | -15 | 0 | 18 |

[单姿态报告](validation/delivery-swine-feeding-solutions.json) 对全部原猪三角与400个原 Structure 组件做 broad-phase 后的真实凸面半空间裁切，未使用木件 AABB 代替最终碰撞。原几何及外扩5mm木件均零相交；额外清距检查允许地面接触，不把地板也要求离脚5mm。

嘴代理取自原 Head 最前端面上的真实顶点：四龄 X=-2.13，Y约 .9463/.9864/1.0293/.9650，已越过槽右边界约X=-2.12并高于槽沿.77。它证明伸到槽沿上方，**不宣称与动态粮堆表面物理相接**。两只后腿各自最低Y均在 .05..065 内，整体最小值 .057；原尺寸没有缩小。

最初建议的 rootPitch=-9.6、head=-15 等组合已保留[失败记录](validation/delivery-swine-feeding-candidate.json)：即使成年嘴尖高过槽沿，脸下缘仍有61个三角穿近板。不能用嘴尖或一个AABB判断整个头安全。

远景原LOD只有整身静态几何，使用普通站姿，不模拟独立腿/头进食。保持原scale、yaw=-90、Y=.05、pitch=0、Z=-.8；rootX为：

```text
-2.032499828338623 + .6428278088569641*size + .025
```

四龄分别约 -1.409670/-1.355030/-1.300389/-1.245749。实际原LOD三角对木件+5mm也通过；未隐藏或缩猪，也未声称远景嘴接粮。近远切换的连贯画面仍需实际Player审查。

## 分段转入/退出

[过渡报告](validation/delivery-swine-feeding-transition.json) 每年龄每段21个样点；退出按同一组几何状态逆序。每个样点全部六部件对木件+5mm零相交，后脚最低Y不低于.05。

1. 在 preFeed=(-1.1,-.8)、yaw=-90 原地抬身。rootPitch、前/后腿从0到表值；raisedHead按age0..3选0/0/-15/-35，头从0到raisedHead。
2. 保持这个raised pose和最终rootY，水平移到表中rootX。
3. 保持root/腿，头从raisedHead降低到表值。
4. 本次无需额外body抬高；settle段为空变化。退出逆序。

不能普通站姿先走到近槽最终root，再瞬间切进食姿态。也不能用rootY简单线性插值替代已验证的后脚支撑高度。

抬身时令u∈[0,1]、floorBias=.05+.007*u、r=rad(rootPitch)、t=rad(rootPitch+hindPitch)，用三个原后腿局部YZ支持点：

```text
(-.375, -.046030282974243164)
(-.37465792894363403, -.07817801833152771)
(-.3732946217060089, -.08632126450538635)
m = min(y*cos(t)-z*sin(t))
rootY = floorBias-size*(.375*cos(r)+.298*sin(r)+m)
```

原后腿389个YZ顶点在 t∈[-30°,0] 的完整最小支持包络已按所有候选线交点和端点验证，这三个点足够；age0的t=-30u，其余三个年龄t=0。JSON保留全部21个设置样点与公式依据。

这只证明**所列采样状态**，不声称任何插值、过冲、整个入场路径的连续时间碰撞都已验完。Root的导航、时间推进及实际Player画面另验。

## 固定站位的小幅点头

[点头报告](validation/delivery-swine-headnod.json) 在最终root和腿不动时，以.5°步长验证了下列连续候选区间：

| age | Head pitch区间 |
|---|---|
| 0 | [6,10.5] |
| 1 | [-3.5,10] |
| 2 | [-17,-6] |
| 3 | [-18,-14.5] |

每个接受样点清木5mm，并给嘴代理3mm额外guard。只改变Head角度时，原局部顶点半径给出到最近样点的位移上界1.40..1.78mm；因此这些区间内部仍至少保留约3.22..3.60mm木清距及正嘴代理guard。这个连续界仅针对固定root/腿的Head小loop，不能扩展成整个猪、导航或转弯全相位通过。

源 NativeSession 初始 age=0、Production 使用 age+1，常规年龄为整数；age≥3尺寸封顶。非整数编辑档没有被上述四表覆盖，不应无验证地在年龄表之间插值。
