# 桌面构建

请选择新的可写目录。构建工具不会覆盖已有目录。

## 输入

| 输入 | SHA-256 |
| --- | --- |
| [日文版 v2.01](https://github.com/danmaq/touhou-ctc-danmakufu/releases/tag/v2.01) 的 `touhou-ctc_2.01.zip` | `df4d89e14d801e4b4e5c4bec11e08c5b064a138022479946a20432dc2514af33` |
| 旧汉化 ZIP（可选） | `2d9788a253e12e1324f74cdfa15e3b1cb529d7ed62d9d5460e224f65f8442c18` |
| [Evo 0.3.1](https://github.com/KaleiAlma/LuaSTG-Evo/releases/tag/v0.3.1) 的 `LuaSTG-Evo_v0.3.1_Linux.zip` | `d088d32a442a1c272c37263545145a62f6292d157d8acae9c94086256924a93f` |
| 同版 `LuaSTG-Evo_v0.3.1_Windows.zip` | `d84d8f6b45e6ddd8be11057419780e467b8341d46d7e8c6630ae58d489e24236` |

只支持上表中的原始 ZIP。引擎可自动下载，也可离线指定。构建生成的 `ctc-full.pack` 包含 373 项媒体，其中 10 项来自弹幕风内置数据。再分发前请核对[素材来源与使用条件](../THIRD_PARTY.md#弹幕风内置素材)。

需要 Python 3.11+、Node.js 22.2+。Linux 另需 C 编译器。可通过 `PYTHON` 和 `CC` 指定路径。

## 独立简中

已有 `zh-Hans/index.json` 时，Linux 传 `--zh-hans /path/to/zh-Hans`，Windows 传 `-ZhHans 'D:\CTC\zh-Hans'`。与旧汉化 ZIP 二选一。无需安装系统字体。

从头生成时需要 Pillow、fontTools 和 Shapely。两个 `--fetch` 分别下载并校验 [THBWiki 快照](https://github.com/Delsin-Yu/THBWiki-Markdown/tree/f616ab0e043a7dd4edc010d573641ac70a056b3b)的 36 页和[文鼎中楷 AR PL UKai](https://deb.debian.org/debian/pool/main/f/fonts-arphic-ukai/fonts-arphic-ukai_0.2.20080216.2.orig.tar.bz2)。清骨隶补字版由本地笔画数据生成。游戏目录不含字体文件。

```sh
python3 -m pip install Pillow==13.0.0 fonttools==4.69.1 shapely==2.2.0
python3 -B tools/thbwiki.py touhou-ctc_2.01.zip --fetch --output build/text
python3 -B tools/zh_bitmap.py touhou-ctc_2.01.zip --text build/text --fetch --output build/zh-Hans
./build.sh touhou-ctc_2.01.zip --zh-hans build/zh-Hans --output build/linux-zh
```

Windows 下使用完整 Python 运行制字工具。

```powershell
py -3 -m pip install Pillow==13.0.0 fonttools==4.69.1 shapely==2.2.0
py -3 -B tools/thbwiki.py touhou-ctc_2.01.zip --fetch --output build/text
py -3 -B tools/zh_bitmap.py touhou-ctc_2.01.zip --text build/text --fetch --output build/zh-Hans
.\build.ps1 -OriginalZip touhou-ctc_2.01.zip -ZhHans build/zh-Hans -OutputDir build/windows-zh
```

离线生成时，将第一条 `--fetch` 换成本地快照的 `sources` 目录，第二条换成 `--font /path/to/ukai.ttc`。字体的 SHA-256 为 `cfc758e69386a21bade8cb3b373fda20d7f2fac6e8904ced2ded98588b63e274`。

新版 `ctc-zh-4` 在制字时生成 `spacing.json`。已有 `ctc-zh-3` 仍可导入，保留原排版。使用新排版时可复用 `text` 目录，重新运行制字和构建命令。[简中映射](../locales/zh-Hans/README.md)列出译文出处和排版规则。[第三方说明](../THIRD_PARTY.md)列出素材和字体许可。

## Linux

使用独立简中资源离线构建

```sh
./build.sh /path/to/touhou-ctc_2.01.zip \
  --engine-zip /path/to/LuaSTG-Evo_v0.3.1_Linux.zip \
  --zh-hans /path/to/zh-Hans --output build/linux-zh
CTC_LANG=ja ./build/linux-zh/東方夢終劇
```

上游引擎要求可用的 OpenGL 4.1 驱动、glibc 2.38 以上、OpenSSL 3 和对应系统库。启动失败时可用 `ldd build/linux/runtime/LuaSTG` 检查缺少的库。

## Windows

从仓库根目录在 PowerShell 执行。路径带空格时加引号。

```powershell
.\build.ps1 -OriginalZip 'D:\CTC\touhou-ctc_2.01.zip' -EngineZip 'D:\CTC\LuaSTG-Evo_v0.3.1_Windows.zip' -OutputDir 'D:\CTC\build-ja'
& 'D:\CTC\build-ja\Touhou-CTC-Modern.exe'
```

旧汉化 ZIP 使用 `-ChineseZip 'D:\CTC\translation.zip'`。系统找不到运行库时检查 [Microsoft C++ x64 运行库](https://aka.ms/vc14/vc_redist.x64.exe)。在 Windows 本机构建会把从原包残机栏取出的魔女帽写入输出 EXE 的图标资源。Linux 上可用 `./build.sh ... --target windows` 打包 Windows 目录，交叉构建保留引擎 EXE 自带图标，魔女帽文件仍位于 `runtime/icons`。

### 软件渲染

若默认驱动黑屏，可从 [Mesa3D 26.3.1](https://github.com/pal1000/mesa-dist-win/releases/tag/26.3.1) 的 `mesa3d-26.3.1-release-msvc.7z` 解压 `x64` 目录。构建时追加 `-MesaDir 'D:\Mesa\x64'` 或 `--mesa /path/to/x64`。工具分别校验 `opengl32.dll` 和 `libgallium_wgl.dll`，只复制到输出的 `runtime/software`。无需替换系统 DLL。

带 Mesa 的构建可运行 `Play.cmd`。系统只检测到 Microsoft 基本显示驱动时会使用软件渲染，其他情况启动原 EXE。仍有黑屏可运行 `Software.cmd`，以 640×480 窗口启动。装有简中的构建另带 `Japanese.cmd`。这些入口共用同一份存档。

### 短音效

默认 `auto`。Linux 如有 pkg-config 和 SDL2 开发文件，构建低缓冲混音器。Windows 可选择 Zig 0.13.0 和 [SDL 2.32.10](https://github.com/libsdl-org/SDL/releases/tag/release-2.32.10) 的 MinGW 开发包，传 `-Sdl2Mingw 'D:\SDL2-2.32.10\x86_64-w64-mingw32'`。交叉编译参数为 `--sdl2-mingw`。可设置 `ZIG` 和 `SDL2_MINGW` 指定位置。

缺少可选混音器时游戏使用 Evo 音效。要求原生混音器时用 `--audio native` 或 `-Audio native`。强制引擎音效用 `--audio evo` 或 `-Audio evo`。

## 仅构建数据

`python3 -B tools/prepare.py /path/to/touhou-ctc_2.01.zip --output build/data` 生成脚本与资源，不下载引擎。
