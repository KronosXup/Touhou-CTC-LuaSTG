# 东方梦终剧 · LuaSTG

[English](README.en.md) · [日本語](README.ja.md)

danmaq《東方夢終劇 ～ Concealed the Conclusion》v2.01 的非官方单人移植，支持 Linux x86_64 和 Windows x64。通过自研 DNH 转译器和兼容层，在 LuaSTG Evo 0.3.1 上运行原作脚本和 danmaq 的 FLAN 库。

保留四种机体、博丽点和末符。F9 版支持高频输入、低速判定点、未满 P 上线收点和跨平台回放。

发行包收录本篇 388 张符卡与 END 制作的 29 张 Another Last Word。在符卡练习的关卡选择页按 C 进入追加列表，按 X 返回。

## 下载

[下载完整游戏](https://github.com/KronosXup/Touhou-CTC-LuaSTG/releases/latest)，解压到可写目录。默认简体中文，含日文。无需另下原包或安装字体。

| 系统 | 启动 | 日文 |
| --- | --- | --- |
| Windows x64 | `Play.cmd`，黑屏时用 `Software.cmd` | `Japanese.cmd` |
| Linux x86_64 | `./東方夢終劇` | `CTC_LANG=ja ./東方夢終劇` |

升级请解压到新目录，备份并复制旧版 `save`。详见[操作与存档](docs/PLAY.md)。

## 从源码构建

准备[日文原包](https://github.com/danmaq/touhou-ctc-danmakufu/releases/tag/v2.01)、Python 3.11 以上和 Node.js 22.2 以上。Linux 还需 C 编译器。仓库仅含源码及配套文档。原包不用解压，构建时自动下载并校验引擎。

**Linux**

```sh
./build.sh /path/to/touhou-ctc_2.01.zip
./build/linux/東方夢終劇
```

**Windows PowerShell**

```powershell
.\build.ps1 -OriginalZip 'D:\Games\touhou-ctc_2.01.zip'
.\build\windows\Touhou-CTC-Modern.exe
```

源码默认构建日文版。需要中文时，按[简中构建步骤](docs/BUILD.md#独立简中)获取译文和字体，再用 `--zh-hans` 或 `-ZhHans` 构建。旧汉化 ZIP 仍用 `--zh` 或 `-ChineseZip`。还原发行包的字形与追加卡见 [F9 完整构建](docs/BUILD.md#f9-完整构建)。

[构建选项](docs/BUILD.md) · [原版差异](DIFFERENCES.md) · [测试](docs/TESTING.md) · [更新记录](CHANGELOG.md)

[参与开发](CONTRIBUTING.md) · [MIT](LICENSE) 仅适用于有权许可的原创部分。原作和依赖的许可见[署名说明](THIRD_PARTY.md)。
