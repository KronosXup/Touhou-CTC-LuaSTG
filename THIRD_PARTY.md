# 原作署名与第三方许可

本项目是非官方移植。完整游戏包仅供非商业使用。仓库 [MIT 许可](LICENSE) 只覆盖贡献者有权授权的原创代码和文档。构建后的游戏目录包含来自不同权利人的内容，复制或分发时需分别核对。

The [MIT license](LICENSE) covers the contributors’ original code and documentation. Upstream scripts, translations, game assets, fonts, the engine and its dependencies retain their own licenses.

## 东方梦终剧

原作《東方夢終劇 ～ Concealed the Conclusion》由 danmaq 制作，Copyright © 2006–2017 danmaq。基准为[日文版 v2.01](https://github.com/danmaq/touhou-ctc-danmakufu/releases/tag/v2.01)。参见[原作许可](https://github.com/danmaq/touhou-ctc-danmakufu#license)。

| 内容 | 处理方式 |
| --- | --- |
| danmaq 的 `*.dnh` | 作者允许按 [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) 使用。对原脚本的引用、适配部分及在本机生成的译文保留相应署名和许可。 |
| danmaq 有权许可的其他原作内容 | 按 [CC BY-NC 4.0](https://creativecommons.org/licenses/by-nc/4.0/) 处理，保留署名和非商业限制。 |
| 另有来源的引擎内置资源、素材及其他作者的作品 | 原权利人保留各自权利。请结合原包的说明和制作人员名单核对。 |

构建工具将 DNH 解析成 Lua，提取脚本表、字库索引和媒体，校正特定纹理的色阶与透明度。用原版字库组合 HUD 字样，从残机图生成应用图标。运行层实现弹幕风接口的子集，提供输入、菜单、存档和回放等适配。修改过任务边界处理、收点、阴阳玉和脚本内部数组操作。具体差异见 [DIFFERENCES.md](DIFFERENCES.md)。

原作基于上海アリス幻樂団／ZUN 的东方 Project。原引擎为 mkm 的東方弾幕風。原版可执行程序不参与构建或运行。仓库不包含原作压缩包、整份 DNH、完整译文表、媒体或提取出的字库。

本项目使用 danmaq 的 FLAN 库，构建时将其 DNH 脚本转译成 Lua。FLAN 包含经 Mc 修改的制作组代码和魔界展望台的弾幕風ライブラリ KDL 部分代码。详见 [FLAN 使用条件](https://raw.githubusercontent.com/danmaq/touhou-ctc-danmakufu/master/th_dnh/lib/FLAN/MANUAL/DATA/main.xml)。

## Spell Card Collection

[東方夢終劇 スペルカードコレクション](https://www5d.biglobe.ne.jp/~end2001/danmaku/thC_SCC.html) 是 END 制作的非官方补丁。可选的 `--scc` 从本地 ZIP 转译追加 LW，沿用本篇的界面与资源。源码仓库不包含该补丁。F9 完整包内含从 R2.01 转译的 29 张追加卡。追加脚本与说明归对应作者所有。

追加卡的简中名称和共用说明来自 THBWiki 编者的[东方梦终剧／符卡／Another Last Word](https://thwiki.cc/東方夢終劇_～_Concealed_the_Conclusion/符卡/Another_Last_Word)，使用下文同一快照与许可。R1.00 的说明按实际数量改为 28 张。

## 弹幕风内置素材

构建时从日文原包的 `th_dnh/th_dnh.dat` 读取以下文件。完整游戏包包含这些文件，源码仓库仅提供提取工具。

| 文件 | 用途与来源 |
| --- | --- |
| `se1up.wav`、`seusespellcard.wav`、`segetspellcardbonus.wav` | 残机奖励、开符、收符。对应 Osabisi 的 [THE MATCH-MAKERS](https://osabisi.sakura.ne.jp/m2/) 旧库中的 `power33.wav`、`don10_a.wav`、`crash16_c.wav`，参见[使用条件](https://osabisi.sakura.ne.jp/m2/material3.html)。 |
| `effect.png`、`font.png`、`magiccircle.png`、`shot.png`、`system.png` | 特效、数字、符卡计时圈、弹图和界面。 |
| `seplayercollision.wav`、`seplayerspellcard.wav` | 被弹和自机放雷。 |

弹幕风的 `th_dnh/readme.txt` 还列出背景素材来源「デジタル素材の部屋」和音效来源 CK GAME FACTORY，未逐项对应。上述五张图和最后两个音效的跨引擎再分发条件尚未确认。项目的 MIT 许可不适用于这些素材。

## 简体中文

`--zh-hans` 使用 THBWiki 编者的[剧情与结局](https://thwiki.cc/東方夢終劇_～_Concealed_the_Conclusion/设定与剧情)、[音乐](https://thwiki.cc/東方夢終劇_～_Concealed_the_Conclusion/音乐)、[符卡](https://thwiki.cc/東方夢終劇_～_Concealed_the_Conclusion/符卡)、[系统](https://thwiki.cc/東方夢終劇_～_Concealed_the_Conclusion/系统)和角色条目。数据取自 Delsin-Yu 的 [THBWiki-Markdown 快照](https://github.com/Delsin-Yu/THBWiki-Markdown/tree/f616ab0e043a7dd4edc010d573641ac70a056b3b)，按游戏顺序匹配，调整空白、换行和控制符。菜单和两处称号另译。文本依据[站点说明](https://thwiki.cc/THBWiki:关于)保留[署名－非商业性使用－相同方式共享 3.0](https://creativecommons.org/licenses/by-nc-sa/3.0/)条款，原作引文和另有标注的作品依各自授权。

对白、结局、音乐室和符卡说明使用[文鼎中楷 AR PL UKai CN](https://deb.debian.org/debian/pool/main/f/fonts-arphic-ukai/)，版本 0.2.20080216。Copyright © 1994–1999 Arphic Technology Co., Ltd.，© 2003–2007 Arne Goetje。2026-12-17 按游戏用字生成三档静态字图，调整字距和描边。

基础简中包的关卡标题使用[清骨隶简体](https://github.com/IIzzaya/project-qing-font/tree/79a2ea595313a43f2c684332a480b9134953925c)的衍生字形 CTC Li Study。Copyright © 1999 Arphic Technology Co., Ltd.，© 2026 Qinggu Li Project。2026-12-17 保留 32 个汉字和顿号，用 [Hanzi Writer Data 2.0.1](https://github.com/chanind/hanzi-writer-data) 补齐 38 字，调整字宽和笔画。另见 [Make Me a Hanzi 来源声明](licenses/MAKEMEAHANZI-COPYING.txt)。

两套字形及其修改适用[文鼎公众授权书](licenses/ARPHICPL.TXT)（[中文](licenses/ARPHICPL.zh-CN.txt)）。保留许可原文与署名。独立简中目录的 `licenses` 内附制字源码 `ukai.py`、`qinggu.py` 和笔画数据 `headings.json`。

发行包的菜单、人物名、称号、符卡名、关卡标题、过场和关内曲名采用梦终剧隶书 1.012。原字体为[王汉宗中隶书繁 1.3](https://github.com/dictcp-snapshot/wangfonts/blob/master/TrueType/wt021.ttf)，© 2002–2004 Dr. Hann-Tzong Wang。2026-12-22 完成简体补字、字距和描边调整，微收「镰」。中文行内数字取自同一字库的全角 ０ 至 ９，另制两档静态字图。字体和衍生字形适用 GPL-2.0-or-later。[字体源码包](https://github.com/KronosXup/Touhou-CTC-LuaSTG/releases/download/F9-W1012D/CTCLi-1.012-source.zip)含可编辑字稿、修改记录与完整许可，也随发行包放在 `font/`。

计分和编号所用的数字、拉丁字母、音符、10 个日文用字、标题底图和装饰取自日文原包。混排英文调整了基线、字距和描边。低速判定点由 `tools/hud.cjs` 生成。

`--zh` 兼容玩家持有的喝茶委员会旧汉化 ZIP。工具只在本地匹配对白、字库、标题与字形，处理部分重复前缀、异体字、符名和排列。汉化内容的权利归相应贡献者，保留汉化包内的署名与说明。此仓库未获授权代其重新许可或发布资源。

## 运行与构建组件

- [LuaSTG Evo 0.3.1](https://github.com/KaleiAlma/LuaSTG-Evo/releases/tag/v0.3.1)，Copyright © 2024 Kalei，采用 [MIT](https://github.com/KaleiAlma/LuaSTG-Evo/blob/v0.3.1/License.txt)。构建时校验上游发行包，Windows 本机构建可替换应用图标。保留[引擎许可](licenses/LuaSTG-Evo.txt)与[依赖告知](licenses/evo)。
- [SDL 2](https://www.libsdl.org/license.php) 用于可选的短音效混音器，采用 [zlib 许可](licenses/SDL2.txt)。Windows 可用 [SDL 2.32.10 MinGW 开发包](https://github.com/libsdl-org/SDL/releases/tag/release-2.32.10) 静态链接。
- 可选 Windows 软件渲染使用 [Mesa3D for Windows 26.3.1](https://github.com/pal1000/mesa-dist-win/releases/tag/26.3.1) 的 MSVC x64 组件。参阅 [Mesa 授权](https://docs.mesa3d.org/license.html)及随附的 [Mesa、LLVM、libclc 许可](licenses/mesa)。只在构建时显式指定该目录才复制到产物。
- Python、Node.js、C 编译器和测试用 LuaJIT 等工具由构建者安装，遵循各自许可。

以上链接用于注明来源，不代表原作者、汉化参与者或上游项目为此移植背书。
