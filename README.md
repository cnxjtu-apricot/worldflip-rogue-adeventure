# 联机弹射练习 · v1.0.0

这是竖屏弹射项目中可独立运行的通用源码。使用 Godot 4.6，入口为根目录 `project.godot`。首次启动时登记 1～20 字的昵称，然后可以单人练习，也可以让三台同局域网的设备使用这份工程建房、按编号加入、各自准备，由房主出发。桌面端按 A、D 或左右键操纵弹板，触屏端使用场内按钮。

公开工程与开发版共用 UDP 房间发现、房号定向查找、ENet 三人等待室、准备/撤回、每人六格装备校验、房主权威敌方血量、楼层同步与最高 27 段连锁。角色卡里的装备抽屉使用实际房间数据。练习场用原创测试目标、三名中性角色和四件演示装备；局内演示连接弹板判定、共享命中与施法。整套商业游戏的角色、武器、剧情、配音、关卡库及成品游玩资源不随仓提供。联机各端应使用同一份角色和装备目录。

## 美术与内容接口

| 内容 | 接入点 |
| --- | --- |
| 大厅、控件、头像、装备和弹板 | `art/provider.gd` 的 `texture(key)` 返回 `Texture2D`；`art/bindings.example.json` 列出大厅、返回、头像、遮罩等键。生产界面传入的 `res://assets/…` 字符串在此工程用作逻辑键。 |
| 角色动画 | `animation(id)` 返回 Godot `SpriteFrames`。大厅使用 `neutral`，队伍精灵使用 `walk_front` 等动作名。 |
| 音效、字体 | `sound(key)` 返回 `AudioStream`，`ui_font()` 返回 `Font`。练习场实际播放已绑定的 `flipper`，文字控件优先使用已绑定字体。 |
| 战斗特效与弹板 | 连锁控件读取 `hud/chain_hex` 的 Alpha 遮罩、`hud/chain_flare`、`hud/chain_label`、`hud/combo/0`～`3` 与 `hud/chain_4`～`9`。弹板纹理、支点、墙的轮廓和贴图朝向分别由绑定与 `prototype_board_geometry.gd` 提供。 |
| 角色、装备、属性与地图 | `scripts/expedition/game_data.gd`、`collectible_buff_data.gd`、`combat_elements.gd`、`scene_catalog.gd`；示例 ID 可替换，需同步更新使用方。 |

将自己有权使用的素材放入 `art/local/`，把 `art/bindings.example.json` 复制为同目录 `bindings.json`，只保留实际用到的项目。在编辑器导入新资源后重启。未设置素材时自动使用中性色卡、Godot 字体和无声回退。私有绑定、素材和 Godot 导入缓存在 Git 忽略列表中。

## 回归

```sh
godot --headless --path . --script res://tests/progression_loot.gd
godot --headless --path . --script res://tests/lan_smoke.gd
```

第一组使用示例目录验证经验、队伍升级、装备掉落和漩涡成长。第二组建立三个本地网络端点，验证从空邀请列表输入房号、同步装备、三人准备、同层开始，到伤害和施法的完整往返。仓内还保留可供下游游戏连接的物理队伍球、随机路径、输入判定、存档写入锁与战斗同步模块。
