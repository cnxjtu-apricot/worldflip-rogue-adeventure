# 给公开工程换上自己的美术

第一次做替换，推荐先画一枚「训练指环」。它默认装在队长赤砂身上，一台电脑就能在等待室看到结果。这个例子走的是游戏实际使用的装备栏，做通以后，同一方法也适用于其他装备、头像和大厅背景。

## 先用附带的弹板试一次

如果想先看一张新纹理如何进入游戏，可从相应版本的 **Releases → Assets** 取 `WorldFlip-v1.0.0-Texture-Examples.zip`。教学包里有青玉和熔铜两款弹板，均为竖向 8 × 48 px 的透明 PNG。两款使用同一个碰撞轮廓，适合按相同的力度比较外观。下面的指环教程则从零制图，指环图片需要自行准备。

1. 解压教学包，将其中的 `art/local/flipper-jade.png`、`art/local/flipper-copper.png` 放入工程同名目录。
2. 首次配置时，把包内的 `art/bindings.jade.json` 复制到工程的 `art/bindings.json`。已有配置时，只把其中 `textures` 下的 `res://assets/common/scenes/paddle.png` 这一项合并进去。
3. 在 Godot 等待导入，按 **F5 → 单人练习**，用 **A/D** 或触屏抬板，观察两块青玉弹板。试熔铜款时改用 `art/bindings.copper.json` 中同一项的值，然后停止并重新运行游戏。

## 画一枚能看清的小图标

装备槽给图标留了 **53 × 53 个界面单位**。建议首张成品做成 **48 × 48 px、透明底的 RGBA PNG**。画布可以更大，但验收时请把预览缩到约 53 px 宽。这个尺寸下，环的外轮廓、中央的孔和一个识别色，比雕刻花纹更容易读清。

以下两条提示词对应同一件装备。任选一种交给能导出透明 PNG 的绘图工具即可。

- **像素金工**　「为竖屏幻想弹射游戏绘制一枚原创训练指环图标。单个厚实的青铜指环，斜侧面，环顶嵌一颗青绿色方石，中央孔洞清晰。轮廓深褐色，有一条金属亮边；六种颜色，整齐的大像素簇，无抗锯齿。完整轮廓居中，四周留约一成透明边距。透明背景，独立道具，无文字、手指、卡框或地面阴影。」
- **珐琅徽章**　「同一件青铜训练指环，做成明亮的原创珐琅游戏徽章。暖金色粗轮廓、饱满的青绿釉面、一道象牙白高光，略倾斜；中心孔透明，轮廓在浅色界面上仍然清楚。正方形透明画布，单件居中，四周留白。只画指环本体，无文字或背景。」

缩小像素稿时用最近邻采样，检查宝石和环孔是否仍分得开。珐琅稿可保留平滑边缘。在图像编辑器中临时切换深、浅两种底色，确认环外和中心孔都能透出底色，并去掉白边或画进图里的棋盘格。公开分享自制素材时确认所用工具、参考图和素材的分发条件。

## 把 PNG 放进装备栏

1. 在公开工程根目录（有 `project.godot` 的目录）下新建 `art/local/`，将处理好的图命名为 `ring.png`。若系统隐藏文件扩展名，确认文件实际没有被命名为 `ring.png.png`。
2. 在 `art/` 下创建 `bindings.json`。第一次试用时可直接填入下面的完整内容。已经有绑定表的项目，请将该条目合并进已有的 `textures` 对象。

```json
{
  "textures": {
    "equipment/band": "res://art/local/ring.png"
  }
}
```

左侧 `equipment/band` 是装备数据中训练指环的图标键。右侧是你自己提供的图片在 Godot 工程中的资源地址。保留这两个字符串的大小写。`res://` 指向工程根目录。现有提供器只接受位于 `res://art/local/` 下的规范路径；给它填一个磁盘绝对路径或带 `../` 的路径都会落回占位图。仓库提供的[绑定清单](../art/bindings.example.json)仅作示例，运行时读取的文件名是 `bindings.json`。

3. 用 Godot 4.6.3 打开工程，等文件系统面板出现 `ring.png` 并完成导入。回到编辑器，若游戏已运行，按 **F8** 停止，再按 **F5** 启动。绑定表在每次游戏进程第一次使用时读取。
4. 首次进入时登记昵称，在主页点 **创建房间**，找到队长 **赤砂**，点卡片下的 **装备 1/6**。抽屉第一格会显示新指环，下面写着「训练指环」。不需要等待其他玩家加入。只替换这张图时，赤砂的属性和装备名称会保持原值，它们由装备数据负责。[装备数据](../scripts/expedition/collectible_buff_data.gd) · [等待室装备抽屉](../scripts/portrait/vortex_lobby_page.gd)

## 其他常用槽位

表中的尺寸是方便起稿的建议。布局由控件或精灵决定，工程没有把建议尺寸写成导入限制。同一个对象有时有两套图，例如等待室卡片显示角色头像，上方席位播放的是队长的小人动画。

| 想替换的位置 | 绑定组与键 | 如何准备、在哪里验收 |
| --- | --- | --- |
| 角色卡头像 | `textures` → `res://assets/portrait/faces/ember.png` | 可用 192 × 224 px 竖幅胸像。把脸放在中上部，四边留出裁切余量，底部还要叠角色名。在自己创建的房间看赤砂卡片。将键中的 `ember` 改为 `tide` 或 `reed` 可分别为青潮、浅草换头像。 |
| 队长席位上的待机小人 | `animations` → `ember` | 读取含 `neutral` 动作的 `SpriteFrames` 资源，制作步骤见下节。仅需一张静态小人时，也可在未绑定动画的情况下绑定 `textures` → `hero/ember`，它会作为回退动画的共用帧。 |
| 其他装备图标 | `textures` → `equipment/pin`、`equipment/coil`、`equipment/crown` | 准备透明正方形图标。等待室中点自己尚未准备的角色头像，给符合属性条件的角色装备物品，保存后打开对应角色的装备抽屉。 |
| 等待室大厅 | `textures` → `res://assets/portrait/vortex_lobby/hall.png` | 以 240∶440（6∶11）的竖幅作画，例如 480 × 880 px。背景居中放大，两侧会被屏幕裁切，下半部也会被队伍面板覆盖。把主要建筑轮廓放在中上部，图里不用烘焙按钮和文字。 |
| 左右弹板 | `textures` → `res://assets/common/scenes/paddle.png` | 先按回退纹理的 8 × 48 px 轮廓校准。竖着画，上端是宽铰链，下端是板尖，外侧透明。代码旋转并翻转同一张图形成两块弹板。在「单人练习」按 A/D 检查两边落球与抬板。精灵按纹理原始像素放大，大尺寸 AI 原稿应先缩小，碰撞轮廓由[弹板几何](../scripts/expedition/prototype_board_geometry.gd)单独定义。 |
| 返回箭头与顶栏 | `textures` → `menu/return_arrow`、`menu/header_bg` | 箭头建议画成指向左侧的白色透明图标，调用方会着色、旋转或翻转。顶栏底图会随控件拉伸，避免把文字画在底图内。普通按钮的背景样式由[菜单绘制](../scripts/portrait/native_menu_art.gd)的 `button()` 决定，`patch()` 创建的面板才读取相应底图。 |
| 连锁演出 | `textures` → `hud/chain_hex`、`hud/chain_flare`、`hud/chain_label`、`hud/combo/0` 至 `3`、`hud/chain_4` 至 `9` | 六角遮罩使用 Alpha 通道，内部不透明、外部透明；彩边和倒计时由着色器生成。闪光、文字和每个数字分别出图。公开示例默认只用文字显示连锁数；把[连锁视图](../scripts/expedition/vortex_chain_view.gd)接入自己的战斗 HUD 后，调用 `push()`、`finish()` 才能看到这套素材。 |

上表中形似旧路径的 `res://assets/…` 也是逻辑键。如此命名是为了兼容已有调用；对应文件仍应放入 `art/local/` 并在 JSON 右侧填真实位置。角色 ID 和装备 ID 可分别从[角色目录](../scripts/expedition/game_data.gd)和[装备目录](../scripts/expedition/collectible_buff_data.gd)查到。

## 用两帧做一个会呼吸的小人

1. 画同一名原创像素角色的两帧正面待机动作，例如每帧 16 × 16 px。两帧使用相同的透明画布、脚底基线和水平中心，只让披风或肩膀相差一个像素。等待室会把小人放大约 3.15 倍，先看轮廓。将两帧存为 `art/local/ember-idle-0.png` 和 `art/local/ember-idle-1.png`。
2. 在 Godot 新建临时的 `AnimatedSprite2D`，在检查器的 **Sprite Frames** 选择 **New SpriteFrames**，点开这个资源。在下方动画面板把默认动作改名为 `neutral`，按顺序将两张 PNG 拖入帧列表。打开循环，先试 2 帧/秒。若工具输出的是一张 32 × 16 px 横向图集，可选 **Add frames from a sprite sheet**，按 2 列、1 行切帧。[Godot 4.6 帧动画操作图解](https://docs.godotengine.org/en/4.6/tutorials/2d/2d_sprite_animation.html)
3. 在检查器中打开 **Sprite Frames** 资源右侧菜单，选择 **Save As…**，将这个资源保存为 `res://art/local/ember.tres`。保存的类型应为 `SpriteFrames`，临时的节点和场景无需接入工程。保留所引用的 PNG 文件。
4. 将下面的 `animations` 组并入现有绑定表。这里展示的是既保留指环，又增加角色动画的完整 JSON。

```json
{
  "textures": {
    "equipment/band": "res://art/local/ring.png"
  },
  "animations": {
    "ember": "res://art/local/ember.tres"
  }
}
```

`animations.ember` 把赤砂这个角色 ID 绑定到一整套命名动作。重启后创建房间，在顶上召集者席位的昵称旁应当看见小人循环呼吸。若你把[队伍球模块](../scripts/expedition/squad_ball.gd)接入自己的场景，可在同一资源中追加 `walk_front`、`walk_back`、`revive` 和 `skill_ready`，用于移动、复活和技能预备。提供器拿到有效的 `SpriteFrames` 后会使用整套资源，自备动作集中的缺项需要自行补齐。

## 哪些画面需要改代码

单人练习里的球、橙色目标、浅色球台由 `_draw()` 直接绘制。给角色换头像后，练习球仍会显示为圆形。如果想给目标换皮肤，可以在 `textures` 中定义自己的键（例如 `"field/target": "res://art/local/target.png"`），然后在[练习场](../sample/field.gd)的 `_draw()` 内替换原来画目标的 `if hp > 0` 分支。粘贴时让 `if` 与函数内其他绘图语句对齐，保留场地和球的绘制。

```gdscript
if hp > 0:
    var target_art := Art.resolve("textures", "field/target") as Texture2D
    if target_art != null:
        draw_texture_rect(target_art, Rect2(TARGET - Vector2(25, 25), Vector2(50, 50)), false)
    else:
        draw_circle(TARGET, 25, Color("e8af58"), true, -1, true)
```

这段代码在原目标中心画一张 50 × 50 的纹理；没配图时继续画原来的圆形。它只替换外观，命中判定仍在 `_physics_process()` 中处理。`resolve()` 让调用方能判断某个槽位是否真的提供了资源；`texture()` 会在取不到图时返回占位纹理。

## 导入后仍看不到图

| 看到的情况 | 检查方法 |
| --- | --- |
| 指环仍是一块色卡 | 确认修改的是 `art/bindings.json`，文件是有效 JSON，双引号、英文逗号和括号都成对。确认编辑器中存在 `res://art/local/ring.png`；到赤砂的装备抽屉查看，最后重新启动游戏。 |
| 角色头像显示了，小人不动 | 头像走 `textures`，席位小人走 `animations`。在编辑器检查 `ember.tres` 的资源类型、`neutral` 的拼写和大小写，确认有两张不同的帧并开启循环。 |
| 弹板比球台还大，或球提前弹开 | 对照 8 × 48 px 起点检查导出图片的实际尺寸、透明边距及铰链方向。需要另一套板形时，一起调整几何文件中的轮廓、偏移与旋转，在两边板尖和铰链分别试弹。 |
| 像素边缘发糊或出现灰色光边 | 首先确认 PNG 的 RGBA 和透明像素。像素图可用 Godot 的 Lossless 压缩；若需要最近邻采样，在显示它的 `CanvasItem` 上设置 **Texture Filter → Nearest**。席位小人已显式开启最近邻，其他控件的采样取决于节点及项目设置。[Godot 纹理导入说明](https://docs.godotengine.org/en/4.6/tutorials/assets_pipeline/importing_images.html) |
| 换到另一台设备后又出现占位图 | 联机传输的是角色、装备等 ID。每个客户端都应自备相应绑定与素材。Git 默认忽略 `art/local/` 和 `art/bindings.json`；自建发行包若采用选择性导出，还需把这些资源和运行时读取的 JSON 纳入导出并用成品验证。 |

完整的读取与回退逻辑见[资源提供器](../art/provider.gd)。音效可以通过 `audio.flipper` 绑定一个 `AudioStream`，抬板时试听；`fonts.ui` 可以绑定一个含中文字形的 `Font`，用于界面标签。两个组的右侧路径也遵循同一套规则。
