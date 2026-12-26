# 《伏魔记》本地资源指南

[返回首页](../README.md)　·　[逐项清单](../tools/requirements.tsv)　·　[检查与组装脚本](../tools/local_project.py)

## 两个入口

- **展示版**直接打开 [game/project.godot](../game/project.godot)。只需要从 LFS 获取模型和字体。可切换构件、运行公开测试、打包展示场景。
- **剧情版**由 `game/` 的共享模块、`runtime/` 的场景与界面、你自行准备的兼容资源共同组成。这里不提供资源包下载。没有这些文件时请使用展示版。

## 兼容包要有什么

下列路径均相对于本地资源包的 `game/`。只使用有权在本地使用、来源可信的文件。包中包含可执行的 GDScript，导入前请检查代码。

| 需要自备 | 工程用在哪里 |
| --- | --- |
| `data/game/classic.json`、各章的地块、道路与角色映射 | 关卡、事件、对话、战斗目录与地图出口 |
| `assets/` 章节图集、标题、立绘、地表、战斗帧、声音和配套字体许可 | 界面、角色、配音和场景表现 |
| `models/` 的其余模型 | 角色、敌人、街道、洞穴、室内陈设等 |
| `view/fmj_enemy_shapes.gd`、`fmj_battle_tracks.gd`、`fmj_cast_offsets.gd`、`fmj_battle_timing.gd` | 内含轮廓、轨迹或逐帧时序数据 |
| `view/fmj_prologue.gd`、`view/fmj_quests.gd` | 内含序章文字标记、剧情线索与任务分支 |

原版 GAM、ROM、完整数据、角色图像和原声均未发布。检查器不会从原版包提取数据。一个兼容包需要以上文件和接口，不能用改名或空白文件代替。

## 先检查，再组装

假设资源包在仓库旁的 `fmj-pack/game`，目标是尚不存在的 `fmj-local`。在公开仓库根目录执行以下命令。检查与组装只使用 Python 3.10+ 标准库，全程离线。

```sh
python3 tools/local_project.py --pack ../fmj-pack/game
python3 tools/local_project.py --pack ../fmj-pack/game --out ../fmj-local
godot --headless --path ../fmj-local --import
godot --path ../fmj-local
```

入口为 [fmj_hd2d.tscn](../runtime/scenes/fmj_hd2d.tscn)。在本地组装目录下，还可以用 `godot --headless --audio-driver Dummy --script res://tests/fmj_battle_input_test.gd` 测试选招、取消和攻击目标。

缺件时工具逐条列出路径或目录里的数量差异，退出码为 2。它检查关键文件是否非空、是否仍是 LFS 指针、所列 JSON 能否解析，以及各素材组的最低文件数。数量相同仍可能有错图、错音或版本不匹配，需要实际导入和测试。

组装过程只向新目录复制文件，跳过缓存、存档目录和编辑器元数据。它使用独立的本地用户目录，不迁移已有进度。组装后的项目、导出物和测试产生的文件请保留在仓库外。部分开发测试使用 POSIX 临时目录，跨平台运行前需调整测试路径。

## 检查公开版

不传参数的 `python3 tools/local_project.py` 只检查展示版主要文件。用 `python3 tools/local_project.py --pack game` 可观察缺少剧情包时的报告。运行资源清单工具前无须安装 Blender。

要研究建模过程，请在副本里准备 `art/` 与 `game/models/`，再用 Blender 5.3 的后台模式执行 `blender --background --factory-startup --python tools/fmj_kit.py`。脚本会清空当前建模场景并重写对应的模型文件。展示版已经带有模型，日常运行不用执行这一步。
