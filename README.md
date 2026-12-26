![伏魔记 · 松下望江，山城初上灯。为本仓库创作的像素题图](docs/cover.webp)

<h1 align="center">伏魔记 · HD-2D</h1>
<p align="center"><b>步步高掌上 RPG 记忆　◆　Godot 4.8　◆　非官方重制工程</b></p>
<p align="center"><a href="game/gallery.gd">▶ 山城造物志</a>　 · 　<a href="game/src/chapter1">翻看内核</a>　 · 　<a href="docs/resources.md">本地资源说明</a>　 · 　<a href="runtime/tests">回归测试</a></p>

小时候玩《伏魔记》，赶路靠的是一格一格数。走到门前，差半步，按多少次确认都不管用。把那块小屏幕搬进三维世界，首先要留住的就是这半步。

项目把格子、事件和回合交给 GDScript，屋檐能有多深、灯笼该照到哪一级台阶，交给 Godot 和 Blender。**公开版可以转动查看 49 件场景模型、运行内核测试。** 七章剧情所需的数据和视听资源没有随仓库发布。

## 壹　山城造物志

<img align="right" width="48%" src="docs/gallery.webp" alt="Godot 实拍，转台上的三清宫与远山">

第一件展品是三清宫。按一下空格，让重檐停在侧面，再看廊柱后面的那一排窗。

<kbd>←</kbd> <kbd>→</kbd> 换件　 <kbd>空格</kbd> 停转或继续　 <kbd>Esc</kbd> 退出

从山门、药炉到墙角的一丛蕨草，展品来自同一套 [三维构件](tools/fmj_kit.py)。[江面](game/view/river.gdshader)和[远山](game/view/shaders/ink_mountains.gdshader)也在实时绘制。右图是公开工程实拍，顶部是概念题图。

<br clear="all">

## 贰　从按键到一场战斗

| 想弄清的事 | 顺着代码看 |
| --- | --- |
| 进门后，长按的确认键会不会顺手买东西？ | [输入边界](game/view/fmj_controls.gd)记录按住与松开，[商店数量测试](runtime/tests/fmj_shop_quantity_test.gd)检查菜单行为。 |
| 走过的山路怎样连成一张图？ | [区域连通](game/src/chapter1/chapter_map_geometry.gd)从脚下向外搜索，[地图日志](game/src/chapter1/chapter_map_journal.gd)保存已到访区域和出口。 |
| 术法选了目标又取消，真气在哪一步扣？ | [选招界面](runtime/view/fmj_battle_selection.gd)负责指向，[回合结算](game/src/chapter1/chapter_combat.gd)处理行动，[战果页](runtime/view/fmj_outcome.gd)显示奖励与成长。 |
| 存档写到一半怎么办？ | [三槽存储](game/src/persistence/save_store.gd)把快照校验、临时写入和备份恢复分开。[兼容层](game/src/persistence/fmj_save_upgrade.gd)处理旧格式。 |

## 叁　开机

准备 Git、Git LFS、Godot **4.8** 和 Python **3.10+**。下面的命令使用 `godot` 作为引擎命令名。首次导入需要等模型处理完毕。

```sh
git clone https://github.com/TaurusGGBOY/bbk-fmj.git
cd bbk-fmj
git lfs install --local
git lfs pull
python3 tools/local_project.py
godot --headless --path game --import
godot --path game
```

也可在 Godot 项目管理器中导入 [game/project.godot](game/project.godot)，按 <kbd>F5</kbd>。若模型下载后只有几行英文，先运行 `git lfs pull`，再重新导入。

<details>
<summary><b>试一试背包上限、隔墙地块，再构建展示包</b></summary>

```sh
python3 tools/inspect_mesh.py
godot --headless --path game --script res://verify.gd
mkdir -p dist
godot --headless --path game --export-pack Gallery ../dist/gallery.pck
godot --main-pack dist/gallery.pck
```

[公开测试](game/verify.gd)遍历所有模型，模拟切换和暂停，并检查满背包叠放、空格回收、区域遮挡和资源缺失。PCK 要用 Godot 加载，里面只装了展示工程。

</details>

## 肆　另一扇门

[剧情主场景](runtime/scenes/fmj_hd2d.tscn)和 [19 份测试及辅助脚本](runtime/tests)保留在 `runtime/`。它们与 `game/` 里的共享代码合起来才是重制工程。完整入口需要自行准备有权使用的兼容资源和六个含数据的本地模块。单独一份 GAM 文件无法启动。见[缺失检查和组装步骤](docs/resources.md)。

欢迎提交可复现的错误、渲染改进和小型测试。请写明 Godot 版本、操作步骤及预期结果，用自制样例复现，别把原版文件、语音或个人存档放进 Issue 和 PR。

---

**署名与范围**　TaurusGGBOY 维护的爱好者非官方项目。源码公开供技术研究、学习交流与怀旧，维护者不以此盈利。原作及第三方权益归各自权利人，本项目不代表官方授权或关联。代码和美术未附统一开源许可证。文楷字体、Godot 及相关署名见[许可与来源](docs/credits.md)。

<p align="center">◆　行囊已收好，下一格见。　◆</p>
