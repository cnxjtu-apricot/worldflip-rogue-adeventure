# 源码阅读指南

打开工程后，第一次运行会先登记昵称。选「单人练习」，能在一个场景里看到从按下弹板到目标扣血的完整过程。再开三端选「创建房间」或「按编号加入」，同一次碰撞就能在三个屏幕上扣除同一份生命。可以从这两条路径开始读，再按需要接入成长、地图或更完整的战斗演出。

## 从按下左板到目标扣血

1. [工程设置](../project.godot)指定启动场景、720 × 1280 的设计分辨率和兼容渲染器。[启动场景](../sample/main.tscn)只放一个铺满视口的 `Control`，页面内容由挂在它上面的脚本创建。
2. [页面入口](../sample/main.gd)的 `_ready()` 连接房间信号，检查昵称，进入首页。`_play()` 创建练习场，把屏幕「左板」「右板」按钮的按下和抬起分别写入 `field.trigger`。要改初次进入时的流程看 `home()`，要改六槽装备编辑看 `_edit()` 和 `_select_equipment()`。
3. [练习场](../sample/field.gd)的 `_physics_process(dt)` 合并键盘和触屏输入，让弹板抬起或落下，推进球的位置。调用 `board.contact()` 找到接触点和法线，在有效的一次挥板中消费动作并调用 `board.launch_velocity()`。球落底会回到起点。这里的小球和圆形目标由 `_draw()` 直接绘制。
4. 球靠近存活目标并朝它运动时，练习场发出 `hit`。页面入口连接这个信号。单人模式命中扣 10 点生命，点「施放技能」扣 15 点；联机模式把伤害提交给房主，各端收到 `enemy_health` 后才更新目标。要改练习伤害，改 `_play()` 里的这两个回调。要改击球手感，改弹板碰撞与出球速度。

| 文件 | 在练习场中负责什么 |
| --- | --- |
| [弹板](../scripts/expedition/prototype_board.gd) | `setup()` 安装两块弹板的支点、贴图和材质。`advance()` 推进挥板角度，`contact()` 做圆与板面的接触测试，`can_launch()`、`consume_stroke()` 和 `launch_velocity()` 共同决定一次上挥能否击球以及出球速度。 |
| [弹板几何](../scripts/expedition/prototype_board_geometry.gd) | `PIVOTS`、`LEFT` 和 `RIGHT` 定义支点与碰撞轮廓。`SPRITE_OFFSETS` 和 `SPRITE_ROTATIONS` 对齐画面。更换同形状的外观时先调贴图；改变板长或铰链位置时再核对碰撞轮廓。 |
| [弹板充能着色器](../scripts/expedition/paddle_charge.gdshader) | 在弹板纹理上沿纵向按 `stage` 和 `progress` 染色并画亮边。练习场的 `pf_charge()` 固定返回零；要预览蓄力外观，可在本地调整这个返回值。 |

## 从登记昵称到三端联机

| 文件 | 入口及数据流向 |
| --- | --- |
| [昵称存档](../sample/profile.gd) | 启动时从 `user://sample_profile.cfg` 读取昵称，`register_guild_name()` 校验后写回。六槽编辑使用另外的房间数据。 |
| [昵称规则](../scripts/expedition/guild_name.gd) | `normalize()` 修整首尾空白并检查可见字符。`length()` 按显示字符计数，组合表情可以作为一个字符。页面和网络共用 1～20 字的约束。 |
| [登记界面](../scripts/portrait/guild_registration.gd) | `setup()` 接收存档对象和成功回调。`_refresh()` 更新字数与按钮状态，`_submit()` 在保存成功后返回首页。 |
| [局域网发现](../scripts/expedition/vortex_lan_discovery.gd) | `advertise()` 公布可加入的房间，`discover()` 和 `poll()` 维护邀请列表。`request_code()` 支持在邀请列表为空时按编号直接查询房主。 |
| [房间号](../scripts/expedition/vortex_room_code.gd) | `create()` 将局域网 IPv4 地址、发现端口偏移和会话后缀编码成八个字符。`normalize()` 处理空格及易混字符，`endpoint()` 解出定向查询地址。跨设备测试应使用同一局域网。 |
| [房间与战斗协议](../scripts/expedition/vortex_lan.gd) | `publish()` 建房，`join_room()` 加入。房主广播合约和难度，成员须提交一致的档位。`player_row()` 校验昵称、队伍和装备。两人或三人全部准备后，房主可以 `start_run()`。房主接收 `submit_damage()` 和 `submit_cast()`，广播共享生命与连锁。连锁窗口为 3 秒，上限 27。 |
| [等待室页面](../scripts/portrait/vortex_lobby_page.gd) | `setup()` 接收上面的房间服务以及离开、编辑两个回调。`select_seat()` 切换查看对象，`toggle_gear()` 展开装备，`can_edit_selected()` 限定只有未准备的本人可修改队伍。换装的实际写入在页面入口。 |

想验证「换装备后对方看到了什么」，沿着页面入口的 `_edit()` → 房间的 `update_loadout()` → `lobby_changed` 信号 → 等待室的 `refresh()` 追踪。若要验证「三人是否都扣了同一个目标的生命」，从房间的 `submit_damage()` 跟到房主的 `apply_hit()` 和各端收到的 `enemy_health`。

## 角色、装备与画面

| 文件 | 可以从哪里改 |
| --- | --- |
| [角色目录](../scripts/expedition/game_data.gd) | `HERO_ORDER` 和 `HEROES` 给出三名示例角色的 ID、名称、属性、PF 类型和费用。`hero_path()` 生成逻辑素材键。增加角色时同步更新两张表，并让所有联机端使用同一份目录。 |
| [装备目录](../scripts/expedition/collectible_buff_data.gd) | `ITEMS` 定义四件示例装备的名称、图标键、限定属性与稀有度。`required_wearer_element()` 供装配查询，`reward_eligible()` 供掉落抽选查询。增加一条数据可让装备进入选择列表；战斗中额外的伤害效果需要自己接入结算。 |
| [属性查询](../scripts/expedition/combat_elements.gd) | `hero_element()` 从角色目录取属性，供装备条件匹配。 |
| [装备规则](../scripts/expedition/run_equipment.gd) | `fits()` 检查属性，`draft_for()` 创建六槽草案，`owners()` 查当前持有者，`valid()` 逐槽检查所有权、重复装备和适配性。装备在同队角色间转移时，页面先清空它原来的槽。 |
| [技能瞄准](../scripts/expedition/skill_aim.gd) | `nearest_enemy()` 从合法的存活单位中选择最近目标。`direction()` 将固定方向、移动方向或目标位置转换成施放方向。预览与命中可以共用这一朝向。 |
| [点击反馈](../scripts/portrait/pointer_feedback.gd) | 在按下鼠标左键或触屏时播放 `tap` 动画。将自备的 `SpriteFrames` 绑定到 `animations.pointer_tap`。可在 `textures` 下添加 `feedback/tap_ring_quarter`，接入一张以右下角为圆心的透明正方形光环纹理。 |
| [队伍费用与人数](../scripts/expedition/party_rules.gd) | 定义起始预算、人数和每页三格的规则。`growth_witness()` 从已拥有角色中寻找一支需要新增预算或人数才能组成的队伍，可用于向玩家解释一次升级的价值。 |
| [美术绑定样例](../art/bindings.example.json) | 给出纹理、动画、音频和字体的键值写法。复制为 `art/bindings.json` 后，给实际接入的资源填写路径。 |
| [资源提供器](../art/provider.gd) | `resolve()` 首次调用时读绑定，只从 `res://art/local/` 加载。各调用方分别使用 `texture()`、`animation()`、`sound()`、`ui_font()`。缺纹理时按键生成色片或透明装饰，缺动画时生成单帧动作，缺音频时返回空。 |
| [战场美术适配](../scripts/expedition/native_art.gd) | `texture()` 和 `frames()` 转接资源提供器。`actor()` 创建带有角色帧集的 `AnimatedSprite2D`，默认播放 `walk_front`。大厅另外从同一帧集取 `neutral`。 |
| [战斗 HUD 取图](../scripts/expedition/native_hud.gd) | `texture("chain_hex")` 会取素材键 `hud/chain_hex`。为下文的连锁头像和数字演出供图。 |
| [竖屏控件](../scripts/portrait/portrait_ui.gd) | `place()` 安排控件，`label()` 创建文字，`picture()` 放置纹理，`element_badge()` 生成属性标记。等待室和首页都用这些入口。 |
| [菜单美术](../scripts/portrait/native_menu_art.gd) | `stylebox()`、`patch()`、`picture()` 和 `button()` 创建面板、图片与按钮，统一菜单控件的外观和文字。 |
| [无底色按钮](../scripts/portrait/menu_chrome.gd) | `bare()` 保留完整点击区域并清空各状态底板，可用于等待室翻页箭头。 |
| [竖屏布局](../scripts/portrait/mobile_layout.gd) | 等待室用 `vertical()` 锚定主体和底栏。扩展到其他场景时，`apply()` 可按设备安全区调整页面，`field()` 可保留战场逻辑坐标并调整显示变换。 |
| [触控区域映射](../scripts/portrait/touch_map.gd) | `mobile()` 判断移动平台或触控预览模式。`defaults()`、`normalize()`、`swap()`、`region_at()` 支持自定义区域绑定。练习场当前直接连接屏幕上的左右板按钮。 |
| [Git 忽略规则](../.gitignore) | 本地实际绑定、`art/local/`、导入缓存和导出凭据都会被忽略。共享一个角色的接入示例时，可以记录逻辑键和规格，无须把自己的素材包一并提交。 |

## 地图、成长与掉落

默认练习场只有一个目标。下面这些脚本可以接到你的出征、奖励和存档界面。已有的成长测试会直接调用其中的角色经验、队伍成长、开箱和漩涡规则。

| 文件 | 规则和入口 |
| --- | --- |
| [合约示例数据](../data/adventure_contract.json) | 含一个练习类别和一个「耐久目标」选项。每个选项有稳定 ID、分数和规则值，每组有互斥组 ID。示例首页默认发送空合约。 |
| [冒险合约](../scripts/expedition/adventure_contract.gd) | `select()`、`blocked_reason()` 处理解锁与互斥，`encode_selection()`、`decode_selection()` 处理分享码。`snapshot()` 保存选择，联机发现和入房使用 `valid_snapshot()` 检查合约。自定义规则值仍需在对应玩法中读取。 |
| [场景目录](../scripts/expedition/scene_catalog.gd) | `ORDER` 与 `chaos.routes` 定义三个示例世界及可抽取的场景 ID。`wall_polygon()` 提供有底部落口的共用碰撞轮廓，新建具有不同边界的场地时可在这里调整。 |
| [世界分区](../scripts/expedition/galaxy_route.gd) | `TIERS` 列出示例世界 ID 和分区。随机路线生成器先检查该目录是否包含请求的世界。 |
| [随机路线](../scripts/expedition/world_node_graph.gd) | `generate(seed, world)` 生成带节点类型、位置和去向的分层路线，`valid_layout()` 校验结果。可试 `generate(42, "meadow")`。当前示例目录收录的是 `meadow`、`quarry` 和 `harbor`，调用时请传世界 ID。 |
| [世界进度](../scripts/expedition/world_route.gd) | `normalize_progress()` 只保留目录中存在的已通关世界并去重，供混沌漩涡判断解锁数量。 |
| [混沌漩涡](../scripts/expedition/chaos_vortex.gd) | `floor_at()` 按种子和楼层确定世界、场景、场地效果及遭遇类型。`preview()` 返回连续三层与对应难度，`scale_stat()` 和 `scale_attack()` 按楼层、档位与敌人类型计算生命和攻击。 |
| [漩涡难度](../scripts/expedition/vortex_difficulty.gd) | `unlocked()`、`multiplier()` 处理解锁与结算倍率。补给运用 `gold_payout()` 和 `shop_price()`，宝箱用 `roll_chest_items()` 实现种子固定的藏品判定。 |
| [角色经验](../scripts/expedition/character_progression.gd) | `award()` 按参战角色更新个人累计经验并生成逐人的升级记录。`level_for()` 和 `progress()` 将总经验换成等级、升级进度与属性倍率。 |
| [局内队伍成长](../scripts/expedition/party_progression.gd) | `fresh()` 初始化本局队伍，`award()` 以遭遇键记录战斗收益，可从上下文读取合约分数。再次结算会拿到原收据。`consume_growth()` 消费升级选择，`restore()` 校验并恢复成长状态。 |
| [战利品抽选](../scripts/expedition/reward_rolls.gd) | 给 `draw_battle_chest()` 传候选 ID、PF 类型、遭遇类型、结算键和随机数生成器，取回箱阶、物品和金币。`valid_battle_chest()` 核对该结果是否符合遭遇约束。 |
| [货币结算](../scripts/expedition/currency_economy.gd) | `expedition_rewards()` 把远征金币与加成换算为玛娜、星导石，`commission_rewards()` 计算委托报酬。函数返回金额供调用方写入存档。 |
| [藏品快照](../scripts/expedition/collectible_snapshots.gd) | `empty_slots()` 创建三个空槽。`valid_slots()` 检查存档中的槽数、远征 ID、时间及物品 ID，可在实现快照选择或覆盖界面时复用。 |
| [武器等级目录](../scripts/expedition/original_weapon_catalog.gd) | 通过 `items` 暴露示例装备目录。`max_rank()` 为目录内装备给出四阶上限，未知装备返回零。 |
| [武器升阶](../scripts/expedition/weapon_rank_progression.gd) | `valid_record()` 核对出发时阶数和本局获得次数，`earned_ranks()` 合成结算后的阶数，`can_advance()` 验证前后两份记录能否衔接。 |
| [战报存储](../scripts/expedition/history_store.gd) | `write()` 把一次远征的详情单独写入文件。`entry()` 生成含摘要与哈希的索引项，`read()` 按 ID 和可选哈希取回详情，`prune()` 清理当前与备份索引均未引用的战报。 |
| [存档写入锁](../scripts/expedition/profile_lock.gd) | `acquire(path)` 为需要共用存档的游戏进程取得写入权。调用方应检查返回对象的 `error` 并在写入期间持有该对象，释放对象时会交还锁。练习用的昵称存档直接使用 `ConfigFile`。 |
| [教程进度](../scripts/training/tutorial_progress.gd) | `fresh()` 创建教程进度，`normalize()` 整理旧档中的阶段、完成或跳过状态、训练结果和已见菜单。可接在自建教程场景的进入和结算处。 |

## 扩展战斗与连锁表现

练习场用独立的小球循环，并直接监听联机信号。要做角色跟随、自动弹射或逐人亮起的连锁头像，可以复用下列模块。涉及 `arena` 的脚本需要宿主场景提供相应的队伍、敌人或 HUD。

| 文件 | 接入点及表现 |
| --- | --- |
| [队伍球](../scripts/expedition/squad_ball.gd) | `set_party()` 建立角色队列，`advance()` 推进运动，`resolve_paddles()` 处理队伍与弹板接触，`place_followers()` 沿队伍轨迹摆放后续角色。冲刺、浮游、掉坑恢复和技能站定都在这里衔接。 |
| [高速运动演出](../scripts/expedition/squad_motion_visual.gd) | `begin_launch()` 和 `begin_dash()` 记录发射或冲刺的起点，`sample()` 采集途经位置，`advance()` 推进寿命，`_process()` 按队伍速度更新风压。可在这里改尾迹长度和残影节奏。 |
| [风压着色器](../scripts/expedition/wind_pressure.gdshader) | `fragment()` 用 `intensity` 和 `phase` 生成像素化弧线与气流，供高速运动演出控制亮度和时间。 |
| [弹射方向提示](../scripts/expedition/paddle_guide.gd) | `show_aim(aim, ball_center)` 读取预估出球速度和接触点，绘出方向线与接触标记。传入空预估会隐藏提示。 |
| [自动战斗输入](../scripts/expedition/simple_auto_combat.gd) | `sample()` 检查队伍球或协力球即将接触哪侧弹板，返回左右按板和队伍冲刺的输入。挥板时间和出球速度仍由弹板、球本身计算。 |
| [Fever 状态](../scripts/expedition/fever_state.gd) | `gain()` 蓄积并触发 Fever，`advance()` 推进持续时间和下一次门槛。`retime()` 保留当前显示比例并调整后续消耗速度。`hit_boss()` 记录本次 Fever 的击倒进度。 |
| [伤害数字累计](../scripts/expedition/damage_number_ledger.gd) | 同一次攻击可共享一个实例。`add()` 按目标和伤害类别累加金额、段数和弱点标志，将结果交给显示层。 |
| [战斗金额与显示](../scripts/expedition/combat_amount.gd) | `hit()` 和 `add()` 对单击和累计数值应用上限，`valid()` 可验证联机与存档输入，`display()` 支持 K、M、E、KE、ME 及科学计数。 |
| [合约在战斗中的效果](../scripts/expedition/player_contract_runtime.gd) | `begin_battle()` 从场景读取合约值，开战、掉坑、冲刺、施法等事件按对应规则处理。每帧调用 `advance()` 推进战斗计时，发起技能前用 `skill_block_reason()` 获取锁定原因。 |
| [联机战场适配](../scripts/expedition/vortex_battle_sync.gd) | `attach(arena, transport)` 订阅网络信号，`register()` 关联同层敌人的稳定键，`submit_hit()` 提交本地计算的伤害。房主回传共享生命后，适配器处理血条、数字和死亡回调；宿主还需要提供生成敌人、末击表现及 HUD 接口。 |
| [连锁头像队列](../scripts/expedition/vortex_chain_view.gd) | 让战斗 HUD 持有该节点。有效施法时 `push()` 逐人点亮头像，最近三个施法者依次排开。连锁结束时 `finish(history)` 根据累计记录收尾；不足四段会直接清除。默认练习场只在上方显示连锁数。 |
| [连锁头像着色器](../scripts/expedition/vortex_chain_portrait.gdshader) | 使用头像颜色和 `hex_mask` 的透明度裁出徽章，`charge` 控制环形进度，`flash` 控制亮起程度；更换轮廓时可替换 `hud/chain_hex` 纹理。 |

## 如何验证自己的改动

从含 `project.godot` 的目录运行。下面两条命令分别独立启动一个 Godot 进程。

```sh
godot --headless --path . --script res://tests/progression_loot.gd
godot --headless --path . --script res://tests/lan_smoke.gd
```

- [成长与掉落回归](../tests/progression_loot.gd)检验个人升级、重复结算不重复发经验、升级选择、三个遭遇类型的开箱数据，以及同种子漩涡预览和解锁条件。改掉落行为时可固定随机种子并增加要检查的结果。
- [三端联机回归](../tests/lan_smoke.gd)在本机建立三个实际网络端点，从空邀请列表按编号加入，依次验证六槽装备同步、三人准备、进同一层、共享扣血与连锁，最后检查换装的保存和取消。修改协议后运行这项测试，再用真实设备验证同一 Wi-Fi 下的发现与加入。

### 招募兑换计数

[recruit_exchange_counter.gd](../scripts/expedition/recruit_exchange_counter.gd) 为四个卡池分别储存抽数。用 `from_legacy()` 迁移集中记录，用 `credit()` 记入已付款的抽数。`starter_candidate()` 筛选共享低星角色与第一年五星角色。`redeem()` 校验角色为本卡池年份的五星，并在余额达到 500 时扣除对应卡池的进度。调用方提供角色名单、星级与登场年份，并负责抽取和发奖。第四年起的角色统一传入年份 `4`。
