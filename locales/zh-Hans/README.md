# 简中映射

[构建步骤](../../docs/BUILD.md#独立简中) · [原作与译者署名](../../THIRD_PARTY.md)

| 数据 | 来源 |
| --- | --- |
| 正篇、EX、PH、结局、关卡标题与说明 | [设定与剧情](https://thwiki.cc/東方夢終劇_～_Concealed_the_Conclusion/设定与剧情) |
| 38 首曲名和曲评 | [音乐](https://thwiki.cc/東方夢終劇_～_Concealed_the_Conclusion/音乐) |
| 001～388 号符卡名和说明 | [符卡](https://thwiki.cc/東方夢終劇_～_Concealed_the_Conclusion/符卡) |
| 四种机体和八个自机符名 | [系统](https://thwiki.cc/東方夢終劇_～_Concealed_the_Conclusion/系统) |
| 道中角色称号 | `epithets.json` 所列的同名日文条目 |

`snapshot.json` 记录各页的 SHA-256。以 `@` 开头的键指角色页，其余键相对梦终剧条目。校验采用 UTF-8 和 LF。

`breaks.json` 记录断行位置，按去除旧换行和全角缩进后的字符数计。`supplement.json` 包含菜单补译、小恶魔及神绮的称号、原作署名和特殊符号。

`headings.json` 保存 70 个标题汉字的笔画中线，`added` 列出清骨隶原字表缺少的 38 个字。`tools/qinggu.py` 重建轮廓和顿号。第 5 面保留原图。

`tools/ukai.py` 使用文鼎中楷的简体字形。字库缺少的「囲壊変戻択撃様権録雑」沿用日版字图。中英混排曲名的英文上移一像素，并在原行宽内调整字距。

`spacing.json` 保存按 640×480 计算的字图偏移。每项为 `[字符序号, 水平偏移, 垂直偏移]`，序号从 1 开始。对白按行索引，练习菜单按槽号和显示倍率索引。行宽、断行和原始文本不变。

更新快照时一并核对页码、编号和原文。结果中的 `text/sources.json` 可按脚本路径与槽号、表名与行号或符卡编号查询。正式脚本沿用 2.01 的对白切分和颜色控制。

## F9

`scc.json` 固定追加卡的来源和校验值。`live-menu.json` 列出动态菜单文字。

`title-fit.json` 以符卡编号索引 31 组微调。列号从 1 开始。`spell` 中的成对步进补偿保持总宽不变。数值键是练习列表显示倍率乘以 100000，记录列号和横纵像素偏移。其余字距由 `tools/zh_layout.py` 计算。

[完整构建](../../docs/BUILD.md#f9-完整构建) · [字库维护](../../tools/ctcfont/README.md)
