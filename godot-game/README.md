# 猫舍猫咖 Godot 版

使用 Godot 4.x，目标为竖屏手机和 Web。当前版本在 Windows 上用 Godot 4.8 stable 验收。

用编辑器导入 `project.godot`，按 **F5** 运行。点击「进入猫咖」即可使用本机存档，账号框尚未接入在线服务。新存档的团子已上岗，约 1.5 秒后第一位客人进店。点击「阵容」中的空位可以安排其他猫咪。

## Web 发布

[在线游玩](https://deliceclq.github.io/cat-cafe-prototype/) · [查看构建与发布记录](https://github.com/Deliceclq/cat-cafe-prototype/actions/workflows/pages.yml)

网页版直接点「进入猫咖」，无需账号。使用支持 WebGL 2 和 WebAssembly 的浏览器。进度通过 Godot 的 `user://` 写入浏览器本地存储。请使用同一个浏览器和设备继续游玩，无痕模式关闭后可能丢失进度。

- GitHub Pages 使用 GitHub Actions 作为发布源。推送 `godot-game/` 或发布工作流的改动到 `main`，或在 Actions 中手动运行 `Publish Godot Web`。工作流校验 Godot 官方二进制包，从工程导出单线程 Web 版本，仅发布导出的文件。构建名带有提交编号，避免新旧资源混用。
- 本地复现时安装 Godot 4.8 stable 对应版本的导出模板，使用 [Web 预设](export_presets.cfg)。从仓库根目录进入 PowerShell 执行下列命令，打开 [本地试玩](http://127.0.0.1:8060/)。

```powershell
$engine = 'G:\Godot_v4.8-stable_win64_console.exe'
$site = (New-Item -Force -ItemType Directory -Path build/web).FullName
& $engine --headless --path godot-game --import --quit
& $engine --headless --path godot-game --export-release Web "$site/index.html"
Copy-Item godot-game/assets/ui/scene_badges/coin.png "$site/paw.png"
Copy-Item godot-game/assets/fonts/OFL.txt, godot-game/web/NOTICE.txt $site
python -m http.server 8060 --bind 127.0.0.1 --directory $site
```

Web 载入页位于 [web/shell.html](web/shell.html)。[字体](assets/fonts/OFL.txt) 由 Noto Sans SC 按游戏用字精简，加入了原创猫爪字形。新增文案时可用 [web-font.py](../scripts/art/web-font.py) 和原版 NotoSansSC-VF.ttf 重新生成。引擎和第三方许可见 [NOTICE.txt](web/NOTICE.txt)。

## 场景入口

[双场景预览](../outputs/godot-hud-compare.png) · [猫咖高清图](../outputs/godot-hud-cafe.png) · [猫舍高清图](../outputs/godot-hud-house.png) · [功能弹窗](../outputs/godot-hud-panels.png) · [提醒与装饰](../outputs/godot-hud-decor.png)

| 位置 | 猫咖 | 猫舍 |
| --- | --- | --- |
| 顶部 | 店长设置、去猫舍、金币 | 店长设置、去猫咖、金币 |
| 左侧 | 事件、物品、图鉴 | 事件、物品、图鉴 |
| 右侧 | 阵容、菜单、宣传、报告、猫咖管理 | 治疗室、派遣、宠物市场、清洁、猫舍管理 |
| 左下 | 猫咖家具布局 | 猫舍家具布局 |
| 右下 | 点击收取图标或金额领取收益 | 今日照护、待照护数量 |
| 底部 | 我的猫咪、繁育、任务、商店 | 我的猫咪、繁育、任务、商店 |

两侧的小箭头可单独收起或展开一列，设置会写入存档。店长设置里可关闭角标提醒。事件列表用于处理邀请，营业报告记录客流和收入。任务页可领取每日喂食、陪玩以及每周收取收益的奖励。

猫咖管理可扩张营业位、暂停迎客，点击「查看店内客人」打开动态营业画面。猫舍管理可以升级容量。繁育需手选两只猫并确认，每条派遣路线手选一至三只。今日照护可一键喂食，点击需要照护的猫可以进入档案。

## 我的猫咪

进入猫咖或猫舍后，点击底部最左边的「我的猫咪」。列表按存档展示所有猫咪，包括正在营业的猫。单屏最多四只，超过四只可上下滑动。点卡片打开档案，可查看完整名字、个性、状态、喂食和陪玩。点击「返回猫咪列表」或按 Esc 返回原来的位置。

顶部显示猫舍容量，头像下方显示品阶，星星代表品质。四条进度条分别对应饱腹、健康、心情和亲密。底部显示猫粮库存，「一键全员喂食」按饱腹从低到高给未吃饱的猫各喂一份。

[新存档截图](../outputs/godot-cat-roster-fresh.png) · [八只猫演示存档](../outputs/godot-cat-roster.png) · [橘猫档案](../outputs/godot-cat-profile.png) · [黑白猫档案](../outputs/godot-cat-profile-tux.png) · [八款猫咪形象](../outputs/godot-cats.png)

界面由 [cat_roster.gd](scripts/cat_roster.gd) 创建。美术源文件为 [cat-roster.cjs](../scripts/art/cat-roster.cjs)，生成的图集与区域表位于 `assets/ui/cat_roster/`。猫咪和圆框各自独立。文字使用系统字体，图集不含字体或玩家数据。图鉴按当前拥有的猫咪点亮八种形象，尚未拥有的品种显示黑色剪影。流浪猫救助也可能出现奶牛猫和三花。

正常运行游戏只需 Godot。重新生成美术时，在已安装 Node.js 22 和 sharp 0.35.5 的环境下从仓库根目录运行以下命令。第一条会更新工程图集，第二条单独导出透明 PNG 和可编辑 SVG。

```powershell
node scripts/art/cat-roster.cjs
node scripts/art/cat-roster.cjs --export outputs/roster-art
```

## 店里没有猫和客人时

从猫咖「管理 → 查看店内客人」进入下列操作所在的动态营业画面。

- 已有存档保留有效排班。读档时会清理重复、失效或由无法工作的猫咪占用的营业位。主动撤下所有猫咪后，重启仍保持空班。
- 有可上岗的猫咪时，点击店内的「安排…上岗」。若猫咪都生病了，可点「免费治疗…并上岗」，使用治疗室已有的免费加速，康复后立即上岗。也可以点空位自行选猫。
- 上岗后的猫咪如果饥饿，或房间需要清洁，点击猫咪可选择喂食或清洁。两项操作分别消耗猫粮或金币，费用会显示在按钮上。
- 若右上角显示「开始营业」，点击后才会迎客。繁育、派遣中的猫咪要等任务结束才能上岗。

使用隔离测试存档的运行截图：[恢复入口](../outputs/godot-cafe-recovery.png) · [治疗后接待客人](../outputs/godot-cafe-recovered.png) · [营业中](../outputs/godot-cafe-live.png) · [营业报告](../outputs/godot-cafe-report.png)。

## 当前猫咖闭环

- 全宽原生 2D 场景，绘制人物、猫咪、桌椅、窗台、猫爬架、猫窝和收银台。
- 客人沿可行走路线进入、等位、到达座位，与猫咪会合互动，消费后到收银台付款，再离店；移动由连续场景绘制表现。
- 普通、爱猫、拍照与 VIP 客人的等待耐心、消费和小费不同。
- 页面直接提供三种菜单、宣传活动、暂停迎客、营业报告、猫咪排班与收取按钮。
- 暂停迎客后店内客人完成消费离场；撤下最后一只猫时，尚未消费的客人离开。
- 咖啡桌提高客流和消费，猫爬架提高互动评价，猫窝加快疲劳恢复，窗台吸引拍照客人，绿植改善客流和环境评价。
- 菜单收入与小费只在客人结账时加入待收取金额；空收取不再生成金币。
- 在线、离线使用同一套营业规则，离线最多结算 12 小时。离线至少 1 分钟且有客人时，重启后猫咖右侧的报告图标出现提醒，打开报告后清除提醒。经营统计与上次结算时间写入 `user://cat_cafe_save.json`，客人对象不保存。
- 场景、UI、客人状态机、寻路和经营结算分别位于 `scripts/cafe_scene.gd`、`cafe_view.gd`、`cafe_customer.gd`、`cafe_room.gd`、`cafe_service.gd`。

## 美术场景与移动端布局

- `assets/ui/main_menu.png` 用作登录前的主界面场景，登录后默认显示 `assets/ui/cafe.png` 猫咖场景。
- `assets/ui/cattery.png` 作为猫舍场景，可通过场景切换图标进入。
- [scene_hud.gd](scripts/scene_hud.gd) 把原有 `assets/ui/badge_*.png` 和新增的 `assets/ui/scene_badges/` 固定在单独的屏幕层。公共、猫咖、猫舍交互由 [common_actions.gd](scripts/common_actions.gd)、[cafe_actions.gd](scripts/cafe_actions.gd) 和 [house_actions.gd](scripts/house_actions.gd) 分别处理。
- 猫咖和猫舍背景会先按 720×1280 竖屏高度完整覆盖，再裁剪横向超出部分。背景支持左右拖动，缩放范围限制在 100%～135%，拖动不会露出场景外的空白。
- 登录界面和场景使用 720×1280 竖屏逻辑分辨率。单指拖动、双指缩放，桌面端用鼠标拖动和滚轮。Windows 下检查了 360×640 和 1080×1920 窗口的画面，手机真机仍待验证。
- [room_cats.gd](scripts/room_cats.gd) 在主场景绘制坐姿猫咪。上岗的猫仅在猫咖显示，治疗和派遣中的猫暂时离开房间。客人和猫咪的动态互动保留在猫咖的店内画面。
- [room_editor.gd](scripts/room_editor.gd) 负责两套独立布局。进入「家具布局 → 开始装饰」后猫咪暂时隐藏。选取已拥有的家具，拖动查看绿色可放区域或红色冲突区域。保存布局才会写入存档，取消可撤销预览。家具加成仍按已拥有的等级计算，收起家具不扣除加成。

[新增图标及家具预览](../outputs/scene-hud-art.png) · [可编辑 SVG 和透明 PNG 素材包](../outputs/scene-hud-art.zip)

新增 12 枚徽章的文字由 Godot 绘制，另有 1 枚猫爪金币和 6 件家具。使用与猫咪图集相同的 Node.js 和 sharp 环境，在仓库根目录运行以下命令更新工程 PNG。附加 `--export 目录` 可单独输出 SVG 和 PNG。

```powershell
node scripts/art/scene-badges.cjs
node scripts/art/room-furniture.cjs
```

## 引擎验收

三组测试共 308 项。单独验证场景按钮时，运行下面的命令，检查 188 项场景切换、触控、弹窗、选猫、提醒、金币与家具布局行为。

```powershell
.\scripts\verify-godot.ps1 -Godot 'G:\Godot_v4.8-stable_win64_console.exe' -HudOnly
```

仅验证猫咪列表时，在仓库根目录执行以下命令。将 `-Godot` 后的路径换成本机控制台版引擎路径。脚本复制一份项目，使用独立存档，运行 40 项模拟触摸、导航、图像匹配、状态和库存检查。

```powershell
.\scripts\verify-godot.ps1 -Godot 'G:\Godot_v4.8-stable_win64_console.exe' -RosterOnly
```

### 猫咖验收

在仓库根目录执行：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/verify-godot.ps1 -Capture
```

可通过 `-Godot` 或环境变量 `GODOT` 指定 Godot 可执行文件。不带 `-Capture` 时以无窗口模式运行。脚本为每次验收生成独立的项目名称，测试场景会核对实际 `user://` 路径，避免覆盖玩家存档。检查包括：

- Godot 导入与脚本编译。
- 48 项规则检查涵盖新存档、手选繁育、排班修复、生病下岗、完整客人流程、座位互斥、菜单/宣传、休息清场、禁止重复收取、日统计和在线/离线一致性等。
- 16 项重启及界面检查涵盖存档、未读报告、模拟触摸事件、菜单/宣传按钮、收取和撤下等。
- 16 项旧存档恢复检查：模拟三只猫生病、营业位残留的存档，在新进程中点击治疗上岗按钮，通过主场景帧循环验证角色位置、互动、结账、离店以及照护、切换场景和再次读档。
- `-Capture` 使用 OpenGL 渲染营业、报告和恢复前后四张截图，保存在脚本输出的临时目录中。

每阶段检查退出码和引擎错误日志，并要求明确的通过结果；进程超过 45 秒会被结束并报告失败。
