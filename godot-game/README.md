# 猫舍猫咖 Godot 版

使用 Godot 4.x，目标为竖屏手机和 Web。当前版本在 Windows 上用 Godot 4.8 stable 验收。

用编辑器导入 `project.godot`，按 **F5** 运行。点击「进入猫咖」即可使用本机存档，账号框尚未接入在线服务。新存档的团子已上岗，约 1.5 秒后第一位客人进店。点击「阵容」中的空位可以安排其他猫咪。

## Web 发布

[在线游玩](https://deliceclq.github.io/cat-cafe-prototype/) · [查看构建与发布记录](https://github.com/Deliceclq/cat-cafe-prototype/actions/workflows/pages.yml)

网页版直接点「进入猫咖」，无需账号。使用支持 WebGL 2 和 WebAssembly 的浏览器。进度通过 Godot 的 `user://` 写入浏览器本地存储。请使用同一个浏览器和设备继续游玩，无痕模式关闭后可能丢失进度。

移动端加载器使用 XMLHttpRequest 并行获取 WASM 和 PCK，按导出的解压后字节数校验。每个请求独立计算停滞时间，连续 25 秒没有进度或下载不完整时最多再试两次。连续 20 秒没有进度时也可手动重载。进度条显示两个文件的平均完成比例。重载不清除 IndexedDB。升级引擎时请检查 Godot 4.8 的 `getModuleConfig`、`initFS` 和 `start` 接口，验证禁用流式编译、断流、弱网和刷新读档。

GitHub Pages 使用 GitHub Actions 发布。推送 `godot-game/`、[Web 构建脚本](../scripts/build-godot-web.py)、[登录图导出脚本](../scripts/art/web-login.gd)或工作流的改动到 `main` 会自动部署，也可以手动运行 `Publish Godot Web`。启动资源包使用提交编号，Godot 引擎和场景图以内容摘要命名，浏览器可以复用未变更的资源。

[Web 预设](export_presets.cfg)排除了旧版徽章、切换图和历史清单。直接从编辑器导出时两张全景图仍在包内。发布脚本在临时工程中单独导出两张全景图。登录页出现后加载猫咖，进入猫咖后加载猫舍。慢网下会保留当前画面，若下载中断，可再次点击进入。更新 Godot 版本时需复核 CTEX 格式和场景分辨率。

本地复现发布包需安装 Python 3.10+ 和 Godot 4.8 stable 对应版本的导出模板。从仓库根目录执行下列命令后，打开 [本地试玩](http://127.0.0.1:8060/)。

```powershell
python -m pip install Pillow==12.2.0
python scripts/build-godot-web.py --godot 'G:\Godot_v4.8-stable_win64_console.exe' --output build/web/site --mobile-art
python -m http.server 8060 --bind 127.0.0.1 --directory build/web/site
```

GitHub Pages 和上述命令使用 `--mobile-art`。本地 Godot 4.8 实测启动资源包约 6 MB，超过 7.5 MB 时构建会提示检查。不同 WebP 编码器版本的产物大小会略有差异。

- 登录背景以 792 × 1408、质量 94 导出单层 WebP，约 431 KB。单独使用 `--mobile-login` 只启用这项优化。
- 猫咖和猫舍全景图按 16∶9 等比缩至 2304 × 1296，使用质量 93 的 WebP。每张图的构建上限是 800 KB。加载时检查文件头、长度和解码后的尺寸，兼容旧的 2816 × 1584 无损图。场景使用原有的逻辑尺寸、家具坐标和 1 至 1.35 倍缩放范围。
- 猫咪、客人、家具和界面图集只重编码临时工程中的无损 WebP。每层解码后的全部 RGBA 字节都要与原图一致，保留透明像素的颜色，避免缩放时出现黑边。
- 原始 PNG、编辑器导出和存档格式保持原样。不传上述两个参数时保留原分辨率与无损贴图，无需安装 Pillow。修改画布或缩放上限后应重新检查手机视口和最大缩放下的细节。

### 在现有静态站点下部署猫咖

需要保留原站首页时，可单独生成 `cat-cafe/` 子目录的压缩包。每次发布请更换 `--name` 的版本号，避免浏览器复用旧资源包。

```powershell
python scripts/build-godot-web.py --godot 'G:\Godot_v4.8-stable_win64_console.exe' --output build/web/standalone --name cats-v1 --mobile-art --static-archive build/web/cat-cafe.tar.gz
```

将生成的 `.tar.gz` 上传至站点外，按构建输出的 SHA-256 校验文件。先确认该站点允许直接访问静态子目录，且没有占用 `/cat-cafe/` 的文件、链接或路由。首次安装时在已确认的站点根目录运行以下命令，将 `/path/to/cat-cafe.tar.gz` 换成上传路径。若目录已存在，命令将停止。

```sh
mkdir -m 755 cat-cafe && tar -xzf /path/to/cat-cafe.tar.gz --no-same-owner --strip-components=1 -C cat-cafe
```

用带结尾斜杠的 `/cat-cafe/` 访问。验收时检查原站首页内容未变，并确认子目录首页返回预期版本的 PCK 文件名。单页应用可能会对缺失的路径返回原站首页，仅检查 HTTP 200 无法确认发布成功。浏览器存档受协议、域名和端口影响，更换站点后不会自动同步。相同来源的不同子目录共用浏览器存储空间。

静态包同时包含预压缩和原始 WASM。支持 gzip 解压的浏览器通过 XHR 获取压缩文件，在本地解压后启动。旧版浏览器或压缩文件校验失败时会使用原始 WASM。无需给整站开启压缩，也不用开启跨源隔离。默认的 GitHub Pages 构建仍由托管服务负责压缩。

已有站点更新时，先在站点外备份旧的猫咖入口。对比新旧资源的文件名和 SHA-256，上传新增的版本化文件，最后在猫咖目录内原子替换 `index.html`。保留旧资源，方便已打开的页面继续运行和恢复旧入口。不要把猫咖的入口文件解压到其他游戏的根目录。

Web 载入页位于 [web/shell.html](web/shell.html)。[字体](assets/fonts/OFL.txt) 由 Noto Sans SC 按游戏用字精简，加入了原创猫爪字形。新增文案时可用 [web-font.py](../scripts/art/web-font.py) 和原版 NotoSansSC-VF.ttf 重新生成。引擎和第三方许可见 [NOTICE.txt](web/NOTICE.txt)。

## 场景入口

[猫咖、猫舍与窗台](../outputs/sumi-rooms.png) · [两间房实录](../outputs/sumi-in-game.gif) · [客人互动](../outputs/sumi-petting.gif) · [图标素材包](../outputs/godot-main-icons.zip)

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

猫咖管理直接显示营业状态、上岗数量、在店人数、等位人数和客座数。可暂停迎客、恢复营业或扩张，关闭面板就能继续看客人互动。猫舍管理可以升级容量。繁育需手选两只猫并确认，每条派遣路线手选一至三只。今日照护可一键喂食，点击需要照护的猫可以进入档案。

## 我的猫咪

点底栏最左边的「我的猫咪」，左右滑动窗台或点两侧箭头切换猫咪。顶部显示已拥有数量和猫舍容量，立绘下方显示名字、品种、品阶、品质和当前状态。四个圆环分别显示饱腹、健康、心情和亲密度，可直接喂食或陪玩。

点头像只切换当前猫咪，超过五只时可以左右拖动单行头像。点「档案」或窗台上的大图查看个性和状态，档案中也可以横滑切猫。点左上角箭头或按 Esc 返回，保留最后选中的猫。喂食和陪玩后显示实际增加的数值及剩余库存。底部显示猫粮和玩具，「一键喂食」按饱腹从低到高给未吃饱的猫各喂一份。

[13 款猫咪形象](../outputs/sumi-coats.png) · [新动作演示](../outputs/sumi-actions.gif) · [图鉴、市场与猫咖管理](../outputs/sumi-menus.png)

界面由 [cat_roster.gd](scripts/cat_roster.gd) 创建。图鉴、市场和流浪猫救助共用 [game_state.gd](scripts/game_state.gd) 的 13 种猫名单，含银渐层、孟加拉豹猫、玳瑁猫、临清狮子猫和土耳其梵猫。图鉴按当前拥有的品种点亮，未拥有的品种显示黑色剪影。市场每天按日期打乱品种顺序，每批 6 只，当天相邻两批的品种不重复。新生猫继承父母一方的品种。

## 猫咪等级与猫咖收益

每只猫独立从 1 级开始，最高 10 级。档案里先看余额、费用和下一级吸引力，点「升级」后再确认。取消、切猫、余额不足和满级都不扣费。升至 2～10 级依次花费 100、180、300、460、680、960、1320、1800、2400 金币。已有存档中缺少等级的猫从 1 级开始，原有品质、品阶、亲密度、排班和金币保留。喂食、陪玩和营业不会产生升级经验。

| 品质 | 基础吸引力 | 基础互动收入（金币/次） |
| --- | ---: | ---: |
| 普通 | 10 | 4 |
| 良好 | 16 | 6 |
| 稀有 | 25 | 9 |
| 臻品 | 38 | 13 |
| 传说 | 55 | 18 |

**单猫吸引力 = 品质基础值 ×（1 + 品阶加成 + 等级加成 + 个性加成）× 健康系数**，四舍五入至小数点后两位。1～3 阶分别加 0%、10%、20%。每升一级加基础值的 2%，满级加 18%。「擅长猫咖」加 15%。健康低于 50 时乘 0.8。初始团子吸引力为 20，升到 2 级为 20.32。

- 只有在岗猫贡献总吸引力。超过 10 点的部分，每点提高 1% 客流，最多加 200%。座位、等待和疲劳仍影响实际接待量。营业阵容和管理面板根据菜单、宣传、客流、顾客类型、座位周转和疲劳恢复估计稳定营业时的分钟收入。
- **单次互动收入 = 基础互动收入 ×（1 + 品阶加成 + 亲密度加成 + 个性加成）**，四舍五入至整数金币。亲密度每满 20 加 10%，最高加 50%。「亲人」加 5%，「擅长猫咖」加 15%。升级通过吸引力影响客流，单次互动价独立计算。
- 顾客完成互动后记住接待猫咪和当次金额，付款时才入账。互动中途被打断不收互动费。报告中每只猫的收入仅统计已付款的互动费，菜单收入和小费分别列出。在线和离线共用结算逻辑。

数值表与公式见 [cafe_economy.gd](scripts/cafe_economy.gd)，升级扣费与存档见 [game_state.gd](scripts/game_state.gd)，顾客、预估和结账见 [cafe_service.gd](scripts/cafe_service.gd)。

### 重新生成猫咪素材

游戏运行时只需要 Godot。猫咪使用 [Blender 模型](../scripts/art/sumi/Sumi.blend) 预渲染的透明 2D 图集。姿势由 [render.py](../scripts/art/sumi/render.py) 生成，毛色、表情与区域表由 [pack.py](../scripts/art/sumi/pack.py) 生成。外轮廓沿用模型本身的透明边缘，保留毛色中的白色花纹。每张窗台立绘占 651×660 像素。

如需重新制作，使用 Blender 4.5 和装有 NumPy、SciPy、Pillow 的 Python，从仓库根目录执行以下命令。可按本机情况调整 Blender 路径。第二条命令会更新 `godot-game/assets/ui/cat_roster/`。旧脚本 `cat-roster.cjs` 和 `cat-poses.cjs` 会覆盖新图集，仅供历史版本使用。

```powershell
& 'G:\Blender\blender-4.5.18-windows-x64\blender.exe' --background --factory-startup scripts/art/sumi/Sumi.blend --python-exit-code 1 --python scripts/art/sumi/render.py -- godot-test-local/sumi-trial/frames
python scripts/art/sumi/pack.py godot-test-local/sumi-trial/frames
```

## 店里没有猫和客人时

在猫咖主场景打开「管理」查看营业状态，打开「阵容」调整上岗猫咪。

- 已有存档保留有效排班。读档时会清理重复、失效或由无法工作的猫咪占用的营业位。主动撤下所有猫咪后，重启仍保持空班。
- 无猫上岗时，管理面板提供「安排…上岗」。若猫咪都生病了，可点「免费治疗…并上岗」，使用治疗室已有的免费加速，康复后立即上岗。也可以在阵容里点空位自行选猫。
- 在岗猫饱腹低于 15 或房间清洁低于 20 时，阵容下方显示喂食或清洁按钮，操作前会显示猫粮或金币消耗。
- 若管理面板显示「开始营业」，点击后才会迎客。繁育、派遣中的猫咪要等任务结束才能上岗。

## 当前猫咖闭环

- 全宽原生 2D 场景，绘制人物、猫咪、桌椅、窗台、猫爬架、猫窝和收银台。
- 客人沿可行走路线进入、等位、到达座位，与猫咪会合互动，消费后到收银台付款，再离店；移动由连续场景绘制表现。
- 普通、爱猫、拍照与 VIP 客人的等待耐心、消费和小费不同。
- 页面直接提供三种菜单、宣传活动、暂停迎客、营业报告、猫咪排班与收取按钮。
- 暂停迎客后店内客人完成消费离场；撤下最后一只猫时，尚未消费的客人离开。
- 咖啡桌提高客流和消费，猫爬架提高互动评价，猫窝加快疲劳恢复，窗台吸引拍照客人，绿植改善客流和环境评价。
- 菜单收入、猫咪互动收入与小费在客人结账时加入待收取金额。空收取不会生成金币。
- 在线、离线使用同一套营业规则，离线最多结算 12 小时。离线至少 1 分钟且有客人时，重启后猫咖右侧的报告图标出现提醒，打开报告后清除提醒。经营统计与上次结算时间写入 `user://cat_cafe_save.json`，客人对象不保存。
- 主场景由 `room_cats.gd` 和 `room_paths.gd` 负责活动与路径。经营面板由 `cafe_actions.gd` 创建，`cafe_customer.gd`、`cafe_room.gd` 和 `cafe_service.gd` 负责顾客行为、座位与结算。

## 美术场景与移动端布局

- `assets/ui/main_menu.png` 用作登录前的主界面场景，登录后默认显示 `assets/ui/cafe.png` 猫咖场景。
- `assets/ui/cattery.png` 作为猫舍场景，可通过场景切换图标进入。
- [scene_hud.gd](scripts/scene_hud.gd) 将 `assets/ui/flat_hud/` 中的图标和底栏固定在单独的屏幕层。猫咪互动爱心和结账金币共用这套图集。公共、猫咖、猫舍交互由 [common_actions.gd](scripts/common_actions.gd)、[cafe_actions.gd](scripts/cafe_actions.gd) 和 [house_actions.gd](scripts/house_actions.gd) 分别处理。
- 猫咖和猫舍背景会先按 720×1280 竖屏高度完整覆盖，再裁剪横向超出部分。背景支持左右拖动，缩放范围限制在 100%～135%，拖动不会露出场景外的空白。
- 登录界面和场景使用 720×1280 竖屏逻辑分辨率。单指拖动、双指缩放，桌面端用鼠标拖动和滚轮。Windows 下检查了 360×640 和 1080×1920 窗口的画面，另用 Chrome 在 390×844 模拟触屏环境检查 Web 版的登录、场景切换、猫咪列表、档案、治疗室和商店。尚未验证手机真机。
- [room_cats.gd](scripts/room_cats.gd) 负责两间房里的自由活动、互动动作和结账提示。上岗猫只在猫咖显示，治疗和派遣中的猫暂时离开房间。休息动作包括坐下摇尾、舔爪、伸懒腰、歪头张望和追尾巴，猫舍还会打盹。每只猫独立随机选取，一轮内不重复，尽量与身边的猫错开。当班猫优先接待客人，生病猫优先休息。客人配对、收入和离线结算由 [CafeService](scripts/cafe_service.gd) 处理。
- [room_paths.gd](scripts/room_paths.gd) 按墙壁、吧台和已保存的家具占地建立可行走区域，给每个座位寻找一对相邻的互动位置。按脚底高度绘制人物、猫和家具，角色经过彼此时可能短暂重叠。
- [cat_sprite.gd](scripts/cat_sprite.gd) 读取 6 张动作图集和一张起身图集。每种猫有 15 帧日常动作、8 帧行走、21 帧新动作和 5 帧起身动作，落座时倒序播放起身动作。每行 10 格，每格 200×184 像素，脚底锚点为 (92, 162)，按移动距离推进步态。[guest_sprite.gd](scripts/guest_sprite.gd) 读取 4 类客人的图集，来源为 [cafe-guests.cjs](../scripts/art/cafe-guests.cjs)。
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

三组测试共 527 项，包含主场景 299 项、猫咪列表与市场 109 项和猫咖 119 项。下列命令验证场景切换、按钮边界与重叠、触控、弹窗、选猫、提醒、金币、家具布局、寻路、动作图集、休息动作轮换与角色互动。

```powershell
.\scripts\verify-godot.ps1 -Godot 'G:\Godot_v4.8-stable_win64_console.exe' -HudOnly
```

仅验证猫咪列表、图鉴和市场时，在仓库根目录执行以下命令。将 `-Godot` 后的路径换成本机控制台版引擎路径。脚本使用独立存档，验证切猫手势、照护、市场刷新、购买读档、领养和繁育。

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
- 84 项规则检查涵盖新旧存档、升级费用、吸引力、30 分钟经营模拟、互动中断与归属、手选繁育、排班修复、生病下岗、完整客人流程、座位互斥、菜单与宣传、休息清场、禁止重复收取、日统计和在线/离线一致性等。
- 18 项重启及界面检查涵盖存档、未读报告、管理摘要、模拟触摸事件、菜单、宣传、收取和撤下等。
- 17 项旧存档恢复检查模拟三只猫生病、营业位残留的存档，在新进程中点击治疗上岗按钮，通过主场景验证角色位置、互动、结账、离店以及照护、切换场景和再次读档。
- `-Capture` 使用 OpenGL 渲染管理、营业、报告和恢复前后五张截图，保存在脚本输出的临时目录中。

每阶段检查退出码和引擎错误日志，并要求明确的通过结果；进程超过 45 秒会被结束并报告失败。
