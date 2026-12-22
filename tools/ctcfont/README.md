# 更新简中字库

在源码目录运行，以下示例以 `build/linux` 为游戏目录。需先启用 [F9 字体包](../../docs/BUILD.md#f9-完整构建)。校验使用 Python 3.11+，制字依赖见 [requirements.txt](requirements.txt)。

```sh
python3 tools/fontpack.py --root build/linux verify
python3 tools/fontpack.py --root build/linux coverage --font new.ttf --list
python3 tools/fontpack.py --root build/linux build --font new.ttf --revision r1 --notice 修改.txt --out ../font-next
```

使用同一系列的完整 TTF，内部版本号取自字体。修改记录使用 UTF-8。输出到新目录，原始文件不变。新字稿须保留已用字、1024 进宽及微收后的「镰」。标题用到的字会从游戏的 ctc-full.pack 重排。字距和换行沿用当前缓存。

简中混排数字单独取自 masters/wang-digits.ttf。更换汉字稿时保留这一页。分数、计时和编号沿用原字图。

仅更新已启用的分区。对白、结局、音乐室和符卡说明仍使用中楷。coverage 分开列出合并稿、王汉宗原库和待补字。补齐后需在桌面和网页同时调整分区，并重验排版。

## 复核

```sh
python3 tools/fontpack.py --root build/linux build --full --out ../font-rebuilt
python3 tools/fontpack.py --root ../font-next verify
```

第一条重建当前 9 张字页、16 张标题和 1 张数字页，核对像素与清单。第二条校验候选。桌面先把候选的 art、src、font 覆盖到同版本的空白测试副本，再运行以下命令。

```sh
python3 tools/fontpack.py --root ../test-game verify --raster
```

复查选机「雾雨」、334 号「镰鼬一闪」、「共29张」、「53分钟的蓝色大海」、「旅人1969」、PH、两行对白和音乐室。

字体与许可在游戏目录的 `font/CTCLi-版本-source.zip`。程序只读取静态字图，不要求玩家安装字体。
