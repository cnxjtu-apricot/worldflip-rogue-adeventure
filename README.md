# WorldFlip

WorldFlip 是受《世界弹射物语》启发的非官方竖屏弹射 Roguelite。你可以独自编队，在随机分岔的路线中战斗、开箱、换装，也可以在通关三个世界后，与同一局域网的两位伙伴一起挑战混沌漩涡。三队共享敌人生命，连续施放技能最高能打出 27 Chain。

## 下载与游玩

打开本仓库的 [Releases](../../releases)，选择版本，在 **Assets** 下按设备下载。完整客户端会在相应版本具备公开分发条件后作为附件提供。

| 设备 | 下载与启动 |
| --- | --- |
| Windows | 下载 Windows 版 `.exe` 后运行。如果提供的是 `.zip`，先完整解压，再打开其中的 `.exe`。 |
| Android | 在手机上下载 `.apk`，点开文件并按系统提示安装。 |

联机时，三台设备使用同一版本并连接同一局域网。房主在混沌漩涡整备时开启「时空联结」，队友点击主城铃铛接受邀请或输入房间号。三人准备完毕后，由房主出发。各版玩法的变化可查阅[更新日志](CHANGELOG.md)。

## 二次开发

仓库提供可独立运行的 Godot 工程。默认入口是一个弹射练习场，附三名示例角色、四件装备和三人联机等待室。示例依靠引擎绘制即可运行，源码树中仅保留代码、配置和文档。

1. 下载仓库源码，用 **Godot 4.6.3 标准版**导入根目录的 [project.godot](project.godot)，按 **F5** 运行。
2. 首次启动时登记昵称，进入「单人练习」。键盘使用 **A / D** 或 **← / →** 操作弹板，触屏使用场内左右板按钮。
3. 调整示例角色、装备或资源绑定后，可以运行下方测试。联机测试会在本机启动三个网络端点，无需准备三台设备。

| 想改什么 | 从哪里开始 |
| --- | --- |
| 球、弹板与命中 | 从[练习场](sample/field.gd)追踪一次击球，改动队伍运动时查看[队伍球](scripts/expedition/squad_ball.gd)。 |
| 角色与装备 | 在[角色目录](scripts/expedition/game_data.gd)和[装备目录](scripts/expedition/collectible_buff_data.gd)定义条目。[装备规则](scripts/expedition/run_equipment.gd)负责槽位和属性限制。联机各端应使用相同的条目 ID。 |
| 联机规则 | [房间与准备状态](scripts/expedition/vortex_lan.gd)管理组队流程，[战斗同步](scripts/expedition/vortex_battle_sync.gd)管理楼层、伤害和施法事件。 |
| 自备美术与声音 | 将有权使用的素材放入 `art/local/`，复制[绑定示例](art/bindings.example.json)为 `art/bindings.json`，填写纹理、`SpriteFrames`、音效或字体的路径，导入后重启。接口在[资源提供器](art/provider.gd)。 |

在工程根目录执行以下命令，依次验证成长与掉落、三端房间与战斗同步。

```sh
godot --headless --path . --script res://tests/progression_loot.gd
godot --headless --path . --script res://tests/lan_smoke.gd
```
