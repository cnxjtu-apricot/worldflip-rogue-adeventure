# 世界弹射物语·冒险故事

**WorldFlip: Rogue Adeventure** 是受《世界弹射物语》启发的非官方竖屏弹射 Roguelite。把队伍弹进敌群，在分岔的路线中战斗、开箱和换装。通关三个世界后，可以带着藏品快照挑战混沌漩涡，也可以邀请同一局域网的一位或两位伙伴共同出发。队伍共享敌人生命，三人接续施放技能最高能打出 27 Chain。

## 下载与游玩

[v1.0.6-r1 发行说明与下载](https://github.com/cnxjtu-apricot/worldflip-rogue-adeventure/releases/tag/v1.0.6-r1) · [历次更新](CHANGELOG.md)

| 版本 | 下载与启动 |
| --- | --- |
| Windows x64 | 下载并运行 [WorldFlip-v1.0.6-r1-Windows-x64.exe](https://github.com/cnxjtu-apricot/worldflip-rogue-adeventure/releases/download/v1.0.6-r1/WorldFlip-v1.0.6-r1-Windows-x64.exe)。 |
| Android | 在手机上下载 [WorldFlip-v1.0.6-r1-Android.apk](https://github.com/cnxjtu-apricot/worldflip-rogue-adeventure/releases/download/v1.0.6-r1/WorldFlip-v1.0.6-r1-Android.apk)，按系统提示安装。 |

更新后新开的普通远征支持中途保存。在战斗暂停页或地图返航页点「保存并退出」，下次启动时选「继续远征」。如果战斗中断，会从本场入场时重新开始。旧版已中断的远征仍按原规则结算。

星见镇右侧的「音乐盒」内置星见镇原曲、节日变奏与精选长曲。点曲目试听，选「设为主界面音乐」即可保存。点击「恢复默认」可切回星见镇原曲。

发行客户端进入混沌漩涡时先选择难度，再点「进入」打开整备。联机时，两台或三台设备使用同一版本，连接同一局域网。房主在整备时开启「时空联结」，队友点击主城铃铛接受邀请，也可以输入等待室底部的房间号。准备前仍可点自己的角色头像调整装备。所有人准备完毕后，由房主出发。[各版更新日志](CHANGELOG.md)

## 二次开发
首先请务必看下本仓库的作者issue！如果有任何需要我提供的其它帮助或者代码请随意提issue！
公开仓提供可直接运行的 Godot 联机弹射练习工程，包含三名示例角色、四件装备、双弹板和三人等待室。完整客户端的角色库、剧情、图像和声音由发行版另行提供。首次运行公开工程时就可以击球和联机，无需下载任何美术包。

1. 克隆本仓库的 **main** 分支，或从首页的 **Code → Download ZIP** 下载当前源码。用 **Godot 4.6.3 标准版**导入根目录的 [project.godot](project.godot)，按 **F5** 运行。最新教程和配套弹板校准都在 main，旧版本标签保留当时的源码。
2. 首次启动时登记昵称，进入「单人练习」。键盘使用 **A / D** 或 **← / →** 操作弹板，触屏使用场内左右板按钮。
3. 按下弹板观察球命中目标，再点「施放技能」对照两种扣血方式。想改手感，从练习场的 `_physics_process()` 读到弹板的 `contact()` 和 `launch_velocity()`；想改示例伤害，看页面入口的 `_play()`。[练习场](sample/field.gd) · [弹板](scripts/expedition/prototype_board.gd) · [页面入口](sample/main.gd)

### 给缺图的地方换上自己的纹理

默认弹板显示为蓝绿色，装备和头像使用色块，部分装饰完全透明。以弹板为例，换图只涉及一张 PNG 和一条绑定。不用改游戏脚本，也不用为左右两边各画一张。

1. **准备图片。** 可以给图像模型输入「原创青玉陶釉弹板，单个竖直物件，宽圆铰链在上，窄端在下，深绿轮廓，三档明暗，透明背景，无文字、无阴影」。裁掉透明留白，导出 **8 × 48 像素 RGBA PNG**，保存到 `art/local/flipper-jade.png`。练习场直接使用纹理像素尺寸，千像素母图会让弹板远大于碰撞区域。
2. **登记纹理。** 新建 `art/bindings.json`，填入下面的内容。左边是弹板代码请求的固定键，右边是你放入工程的文件。已有配置时，将这一项合并进原来的 `textures` 对象。

```json
{
  "textures": {
    "res://assets/common/scenes/paddle.png": "res://art/local/flipper-jade.png"
  }
}
```

3. **进场检查。** 切回 Godot，等 PNG 导入完成，停止正在运行的游戏，再按 F5 进入「单人练习」。两侧弹板都应换色。依次按 A、D 检查宽端是否留在支点、窄端是否随挥板抬起。若仍是默认颜色，先核对 PNG 是否出现在编辑器的「文件系统」、路径大小写是否一致，再核对绑定文件名。

随版本准备的 `WorldFlip-v1.0.0-Texture-Examples.zip` 含青玉与熔铜两套弹板、各自的绑定文件、生成母图与提示词。在同一练习场切换两套配置，就能看到哪些变化来自贴图。头像、等待室、六槽装备和角色动画各有自己的接入点；练习场的圆球和目标由 `_draw()` 绘制。完整操作见[自备纹理与动画指南](docs/ART_GUIDE.md)。

### 从哪段代码入手

| 想改什么 | 从哪里开始 |
| --- | --- |
| 球、弹板与命中 | [练习场](sample/field.gd)每个物理帧读取输入、推进球、判定碰撞并发出命中信号。[队伍球](scripts/expedition/squad_ball.gd)是供更完整战斗接入的运动模块。 |
| 角色与装备 | 在[角色目录](scripts/expedition/game_data.gd)和[装备目录](scripts/expedition/collectible_buff_data.gd)定义条目。[装备规则](scripts/expedition/run_equipment.gd)负责槽位和属性限制。联机各端应使用相同的条目 ID。 |
| 联机规则 | [房间与准备状态](scripts/expedition/vortex_lan.gd)管理组队流程，[战斗同步](scripts/expedition/vortex_battle_sync.gd)管理楼层、伤害和施法事件。 |
| 自备美术与声音 | 将有权使用的素材放入 `art/local/`，复制[绑定示例](art/bindings.example.json)为 `art/bindings.json`，填写纹理、`SpriteFrames`、音效或字体的路径，导入后重启。接口在[资源提供器](art/provider.gd)。 |

[逐文件源码指南](docs/CODE_GUIDE.md)覆盖全部 51 个 GDScript 和 3 个着色器，以及场景、配置与测试。每组按实际调用顺序说明入口、数据去向和适合修改的位置，也标出了供下游接入的模块。

### 验证改动

安装 Godot 4.6.3 标准版并将可执行文件加入 PATH 后，在工程根目录执行下列命令。第一条验证经验、掉落及漩涡成长，第二条在本机启动三个网络端点，验证房号加入、六槽换装、三人准备、共享伤害和连锁。

```sh
godot --headless --path . --script res://tests/progression_loot.gd
godot --headless --path . --script res://tests/lan_smoke.gd
```
