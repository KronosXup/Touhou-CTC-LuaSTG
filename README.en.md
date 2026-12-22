# Touhou CTC · LuaSTG

[简体中文](README.md) · [日本語](README.ja.md)

An unofficial single-player port of danmaq’s *東方夢終劇 ～ Concealed the Conclusion* v2.01 for Linux x86_64 and Windows x64. The DNH translator and compatibility layer run the original scripts and danmaq’s FLAN library on LuaSTG Evo 0.3.1.

F9 keeps movement on 60 Hz ticks and samples short presses between ticks. The release includes the original 388 cards and 29 Another Last Words from END’s Spell Card Collection. Press C on the Spell Practice stage list to open them and X to return.

## Download

[Download the complete game](https://github.com/KronosXup/Touhou-CTC-LuaSTG/releases/latest) and extract it to a writable folder. The game defaults to Simplified Chinese and includes Japanese. Back up `save` before upgrading.

| Platform | Start | Japanese |
| --- | --- | --- |
| Windows x64 | `Play.cmd` (`Software.cmd` for a black screen) | `Japanese.cmd` |
| Linux x86_64 | `./東方夢終劇` | `CTC_LANG=ja ./東方夢終劇` |

## Build from source

Keep the [Japanese v2.01 ZIP](https://github.com/danmaq/touhou-ctc-danmakufu/releases/tag/v2.01) intact. Install Python 3.11+ and Node.js 22.2+. Linux also requires a C compiler. This source tree contains no game assets. The build downloads and verifies Evo.

```sh
./build.sh /path/to/touhou-ctc_2.01.zip
./build/linux/東方夢終劇
```

```powershell
.\build.ps1 -OriginalZip 'D:\Games\touhou-ctc_2.01.zip'
.\build\windows\Touhou-CTC-Modern.exe
```

Use `--output` or `-OutputDir` for a fresh destination. For offline builds pass the official Evo ZIP with `--engine-zip` or `-EngineZip`. Japanese is the default. The [translation tools](docs/BUILD.md#独立简中) can fetch the text and font with `--fetch`. Pass the generated directory with `--zh-hans` or `-ZhHans`. Use `--zh` or `-ChineseZip` for the legacy translation ZIP.

To include the [SCC add-on](docs/BUILD.md#another-last-word) and [F9 lettering](docs/BUILD.md#f9-完整构建), pass `--scc` and `--lettering` with the corresponding ZIP files. The Windows options are `-SccZip` and `-Lettering`.

Arrows move, Shift focuses, Z fires or confirms, X uses a spell or cancels, and C launches or detonates an orb. Esc pauses. High-rate input and earlier item pickup can change combat outcomes. Danmakufu saves and replays are incompatible.

If progress opens read-only, close the game and back up `save`. Preserve the damaged file and copy `records.dat.bak` to `records.dat`. F5 retries a failed write.

[Build options](docs/BUILD.md) · [Differences](DIFFERENCES.md) · [Attribution](THIRD_PARTY.md) · [MIT for original contributions](LICENSE)
