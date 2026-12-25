# 美术资源

此目录存放 2026-12-25 UI 资源，供 Godot 4.x 使用。

## 场景背景

- `scenes/main_menu.png`：登录后的主界面背景，竖屏 1584×2816
- `scenes/cafe.png`：猫咖场景背景，横向全景 2816×1584
- `scenes/cattery.png`：猫舍场景背景，横向全景 2816×1584

猫咖和猫舍背景保持原始比例，运行时通过 `TextureRect` 或 `Sprite2D` 放入可拖动的场景容器，并限制容器边界。

## 功能图标

`icons/badge_01_manager.png` 至 `badge_10_dressup.png` 是右下角功能入口。图标放在 `CanvasLayer` 中，固定于屏幕右下角，不随场景拖动或缩放。

## 场景切换

`icons/switch_01_cattery*.png` 和 `icons/switch_02_cafe*.png` 是猫舍/猫咖切换按钮。大图适合作为按钮贴图，`_512` 版本适合手机端缩略按钮。
