# Godot 4.8 Web 单线程 2D 模板

[发布脚本](../build-godot-web.py)和 [GitHub Pages](../../.github/workflows/pages.yml) 使用仓库内的 `cat-cafe-4.8-web.zip`。普通开发只需按[工程说明](../../godot-game/README.md#web-发布)安装 Godot 4.8 stable 编辑器、Python 和 Pillow。脚本在临时工程设置 Release 模板，保留本机的导出预设和 F5 运行环境。

模板保留 WebGL 2、JavaScriptBridge、GDScript、GUI、FreeType、TextServerFallback 和 WebP。场景使用核心的 AStarGrid2D。模板省去了 3D、2D 物理和导航服务器等当前游戏用不到的功能。新增引擎功能或更换字体前请核对 [profile.py](profile.py)，特别是复杂文字排版。中文界面需更新 CatCafeSC.ttf 子集。部署目录保留 [Godot 及第三方许可](../../godot-game/web/NOTICE.txt)和字体许可。

## 重新编译

1. 下载 [Godot 4.8-stable 源码](https://codeload.github.com/godotengine/godot/zip/refs/tags/4.8-stable)。本次使用的 ZIP 的 SHA-256 为 `9418ebf2616e6c55cccf7a596fc29355bc04a01c580abffc19dd7bedf0f0ea36`。
2. 使用 Python 3.12.14、SCons 4.10.1、zstandard 0.26.0 和 Emscripten 6.0.12。先通过 emsdk 激活该版本并载入环境。在仓库根目录取得配置的绝对路径，切到 Godot 源码目录构建。

```powershell
$dest = (Resolve-Path scripts/godot-web).Path
Set-Location '<解压后的 Godot 源码目录>'
python -m SCons platform=web target=template_release "profile=$dest/profile.py" -j8
Copy-Item bin/godot.web.template_release.wasm32.nothreads.zip "$dest/cat-cafe-4.8-web.zip"
(Get-FileHash "$dest/cat-cafe-4.8-web.zip" -Algorithm SHA256).Hash.ToLowerInvariant() | Set-Content "$dest/template.sha256" -Encoding ascii
```

3. 回到仓库根目录，用发布脚本导出 `--mobile-art`。脚本首先校验 [ZIP 摘要](template.sha256)，再逐字节比对导出的 WASM 和模板中的 `godot.wasm`。WASM 的 gzip -6 体积预算为 6.5 MB，移动启动包的原始体积预算为 4 MB。不同工具链和 ZIP 时间戳可能改变摘要，重建后要一起提交模板与摘要。
4. 执行 `node --test tests/*.test.cjs` 和工程说明中的 Godot 验收。在手机触屏视口验证登录、双场景切换、图集、猫咪档案、照护、营业报告和读档。检查首次进入猫咖时没有请求猫舍资源，再次打开时复用引擎和启动包。同步更新 Godot 版本时也要检查工作流中的编辑器校验值、Web 加载器 API 与第三方许可。
