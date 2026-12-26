# 猫舍猫咖 Godot 版

使用 Godot 4.x，目标为竖屏手机和 Web。当前版本在 Windows 上用 Godot 4.8 stable 验收。

用编辑器导入 `project.godot`，按 **F5** 运行。点击「进入猫咖」即可使用本机存档，账号框尚未接入在线服务。新存档的团子已上岗，约 1.5 秒后第一位客人进店。点击「阵容」中的空位可以安排其他猫咪。

## Web 发布

[在线游玩](https://deliceclq.github.io/cat-cafe-prototype/) · [查看构建与发布记录](https://github.com/Deliceclq/cat-cafe-prototype/actions/workflows/pages.yml)

网页版直接点「进入猫咖」，无需账号。使用支持 WebGL 2 和 WebAssembly 的浏览器。进度通过 Godot 的 `user://` 写入浏览器本地存储。请使用同一个浏览器和设备继续游玩，无痕模式关闭后可能丢失进度。

移动端加载器使用 XMLHttpRequest 并行获取 WASM 和 PCK，按导出的解压后字节数校验。每个请求独立计算停滞时间，连续 25 秒没有进度或下载不完整时最多再试两次。连续 20 秒没有进度时也可手动重载。进度条显示两个文件的平均完成比例。重载不清除 IndexedDB。升级引擎时请检查 Godot 4.8 的 `getModuleConfig`、`initFS` 和 `start` 接口，验证禁用流式编译、断流、弱网和刷新读档。

GitHub Pages 使用 GitHub Actions 发布。推送 `godot-game/`、[Web 构建脚本](../scripts/build-godot-web.py)或工作流的改动到 `main` 会自动部署，也可以手动运行 `Publish Godot Web`。启动资源包使用提交编号，Godot 引擎和场景图以内容摘要命名，浏览器可以复用未变更的资源。

[Web 预设](export_presets.cfg)排除了旧版徽章、切换图和历史清单。直接从编辑器导出时两张全景图仍在包内。发布脚本会在临时工程中把两张全景图单独导出，直接复用 Godot 4.8 的无损 WebP 数据，不缩放或重新编码。登录页出现后加载猫咖，进入猫咖后加载猫舍。慢网下会保留当前画面，若下载中断，可再次点击进入。更新 Godot 版本时需复核 CTEX 格式和场景分辨率。

本地复现发布包需安装 Python 3.10+ 和 Godot 4.8 stable 对应版本的导出模板。从仓库根目录执行下列命令后，打开 [本地试玩](http://127.0.0.1:8060/)。

```powershell
python scripts/build-godot-web.py --godot 'G:\Godot_v4.8-stable_win64_console.exe' --output build/web/site
python -m http.server 8060 --bind 127.0.0.1 --directory build/web/site
```

Web 载入页位于 [web/shell.html](web/shell.html)。[字体](assets/fonts/OFL.txt) 由 Noto Sans SC 按游戏用字精简，加入了原创猫爪字形。新增文案时可用 [web-font.py](../scripts/art/web-font.py) 和原版 NotoSansSC-VF.ttf 重新生成。引擎和第三方许可见 [NOTICE.txt](web/NOTICE.txt)。

## 场景入口

[两间房的主界面](../outputs/godot-main-pair.png) · [猫咖高清图](../outputs/godot-main-cafe.png) · [猫舍高清图](../outputs/godot-main-house.png) · [图标素材包](../outputs/godot-main-icons.zip)

[新版界面预览](../outputs/godot-ui-preview.png) · [猫舍实录](../outputs/godot-walk8-house.gif) · [步态特写](../outputs/godot-walk8-detail.gif)

主界面及功能预览使用独立演示存档，桌面版的账号输入区在 Web 版中隐藏。登录页、快捷入口、经营详情、猫咪档案与功能弹窗共用一套扁平插画和图标，弹窗样式由 [flat_ui.gd](scripts/flat_ui.gd) 统一管理。

进入猫咖后可以直接看到客人进店、等位、与当班猫互动、喝饮品和结账。普通客人、爱猫客人和 VIP 会蹲下摸猫，拍照客人会举起相机。右下角待收取金额在客人付款后增加。新存档仍以三只猫开局。

| 位置 | 猫咖 | 猫舍 |
| --- | --- | --- |
| 顶部 | 店长设置、去猫舍、金币 | 店长设置、去猫咖、金币 |
| 左侧 | 事件、物品、图鉴 | 事件、物品、图鉴 |
| 右侧 | 阵容、菜单、宣传、报告、猫咖管理 | 治疗室、派遣、宠物市场、清洁、猫舍管理 |
| 左下 | 猫咖家具布局 | 猫舍家具布局 |
| 右下 | 点击收取图标或金额领取收益 | 今日照护、待照护数量 |
| 底部 | 我的猫咪、繁育、任务、商店 | 我的猫咪、繁育、任务、商店 |

两侧的小箭头可单独收起或展开一列，设置会写入存档。店长设置里可关闭角标提醒。事件列表用于处理邀请，营业报告记录客流和收入。任务页可领取每日喂食、陪玩以及每周收取收益的奖励。

猫咖管理可扩张营业位、暂停迎客，点击「查看店内客人」可查看座位、顾客状态和当班猫咪详情。猫舍管理可以升级容量。繁育需手选两只猫并确认，每条派遣路线手选一至三只。今日照护可一键喂食，点击需要照护的猫可以进入档案。

## 我的猫咪

点底栏最左边的「我的猫咪」，左右滑动窗台或点两侧箭头切换猫咪。顶部显示已拥有数量和猫舍容量，立绘下方显示名字、品种、品阶、品质和当前状态。四个圆环分别显示饱腹、健康、心情和亲密度，可直接喂食或陪玩。

点头像只切换当前猫咪，超过五只时可以左右拖动单行头像。点「档案」或窗台上的大图查看个性和状态，档案中也可以横滑切猫。点左上角箭头或按 Esc 返回，保留最后选中的猫。喂食和陪玩后显示实际增加的数值及剩余库存。底部显示猫粮和玩具，「一键喂食」按饱腹从低到高给未吃饱的猫各喂一份。

[新存档截图](../outputs/godot-cat-roster-fresh.png) · [演示存档](../outputs/godot-cat-roster.png) · [橘猫档案](../outputs/godot-cat-profile.png) · [黑白猫档案](../outputs/godot-cat-profile-tux.png) · [八款猫咪形象](../outputs/godot-cats.png)

界面由 [cat_roster.gd](scripts/cat_roster.gd) 创建。美术源文件为 [cat-roster.cjs](../scripts/art/cat-roster.cjs)，高清立绘图集与区域表位于 `assets/ui/cat_roster/`，每张立绘占 651×660 像素。图鉴按当前拥有的猫咪点亮八种形象，尚未拥有的品种显示黑色剪影。流浪猫救助也可能出现奶牛猫和三花。

正常运行游戏只需 Godot。[猫咪与客人素材包](../outputs/cat-roster-art.zip)包含猫咪坐姿、动作图集和绘图脚本。重新生成美术时，在已安装 Node.js 22 和 sharp 0.35.5 的环境下从仓库根目录运行以下命令。前三条更新工程图集，最后一条单独导出坐姿和旧版界面组件的透明 PNG 和可编辑 SVG。

```powershell
node scripts/art/cat-roster.cjs
node scripts/art/cat-poses.cjs
node scripts/art/cafe-guests.cjs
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
- [scene_hud.gd](scripts/scene_hud.gd) 将 `assets/ui/flat_hud/` 中的图标和底栏固定在单独的屏幕层。猫咪互动爱心和结账金币共用这套图集。公共、猫咖、猫舍交互由 [common_actions.gd](scripts/common_actions.gd)、[cafe_actions.gd](scripts/cafe_actions.gd) 和 [house_actions.gd](scripts/house_actions.gd) 分别处理。
- 猫咖和猫舍背景会先按 720×1280 竖屏高度完整覆盖，再裁剪横向超出部分。背景支持左右拖动，缩放范围限制在 100%～135%，拖动不会露出场景外的空白。
- 登录界面和场景使用 720×1280 竖屏逻辑分辨率。单指拖动、双指缩放，桌面端用鼠标拖动和滚轮。Windows 下检查了 360×640 和 1080×1920 窗口的画面，另用 Chrome 在 390×844 模拟触屏环境检查 Web 版的登录、场景切换、猫咪列表、档案、治疗室和商店。尚未验证手机真机。
- [room_cats.gd](scripts/room_cats.gd) 负责两间房里的自由活动、互动动作和结账提示。上岗猫只在猫咖显示，治疗和派遣中的猫暂时离开房间。猫舍的猫会散步、眨眼、摇尾巴、舔爪或打盹。主场景与店内详情共用同一个 [CafeService](scripts/cafe_service.gd) 实例，客人配对、状态、收入和离线结算都由它处理。
- [room_paths.gd](scripts/room_paths.gd) 按墙壁、吧台和已保存的家具占地建立可行走区域，给每个座位寻找一对相邻的互动位置。按脚底高度绘制人物、猫和家具，角色经过彼此时可能短暂重叠。
- [cat_sprite.gd](scripts/cat_sprite.gd) 和 [guest_sprite.gd](scripts/guest_sprite.gd) 分别读取 8 款猫咪和 4 类客人的透明图集。修改 [cat-poses.cjs](../scripts/art/cat-poses.cjs) 后需同时生成列表坐姿和移动图集。每款猫咪有 15 个日常姿势、8 帧行走和 5 帧起身动作，落座时倒序播放起身动作。两张移动图集各有四种猫，每行 10 格，每格 200×184 像素。各帧的脚底锚点为 (92, 162)，按移动距离推进步态。闲逛每秒播放 12～14 帧，落脚时肩膀下沉、摆腿时爪子向胸前收起。客人动作来自 [cafe-guests.cjs](../scripts/art/cafe-guests.cjs)。
- [room_editor.gd](scripts/room_editor.gd) 负责两套独立布局。进入「家具布局 → 开始装饰」后猫咪暂时隐藏。选取已拥有的家具，拖动查看绿色可放区域或红色冲突区域。保存布局才会写入存档，取消可撤销预览。家具加成仍按已拥有的等级计算，收起家具不扣除加成。

[图标、底栏和界面插画](../outputs/godot-main-icons.zip)由 [flat-hud.cjs](../scripts/art/flat-hud.cjs) 和 [window-art.cjs](../scripts/art/window-art.cjs) 生成。修改后用第一条命令同步刷新图集和区域表。第二条命令将可编辑 SVG 与独立透明 PNG 导出到指定目录。部分 PNG 带有程序生成的奶白描边。

```powershell
node scripts/art/flat-hud.cjs
node scripts/art/flat-hud.cjs --export outputs/flat-art
```

[旧版徽章和家具预览](../outputs/scene-hud-art.png) · [旧版素材包](../outputs/scene-hud-art.zip)

Web 载入页仍使用原有的猫爪金币。以下命令用于更新旧版徽章、猫爪金币和场景家具。

```powershell
node scripts/art/scene-badges.cjs
node scripts/art/room-furniture.cjs
```

## 引擎验收

三组测试共 410 项，包含主场景 257 项、猫咪列表 73 项和猫咖 80 项。单独验证主场景时，运行下面的命令，检查 257 项场景切换、按钮边界与重叠、触控、弹窗、选猫、提醒、金币、家具布局、寻路、起身与落座、角色互动行为。

```powershell
.\scripts\verify-godot.ps1 -Godot 'G:\Godot_v4.8-stable_win64_console.exe' -HudOnly
```

仅验证猫咪列表时，在仓库根目录执行以下命令。将 `-Godot` 后的路径换成本机控制台版引擎路径。脚本复制一份项目，使用独立存档，运行 73 项模拟触摸、鼠标拖动、横向切猫、导航、图像匹配、状态和库存检查。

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
