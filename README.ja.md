# 東方夢終劇 · LuaSTG

[简体中文](README.md) · [English](README.en.md)

danmaq 制作『東方夢終劇 ～ Concealed the Conclusion』v2.01 の非公式移植です。独自の DNH 変換ツールと互換レイヤーを使い、原作のスクリプトと danmaq の FLAN ライブラリを LuaSTG Evo 0.3.1 上で動作させます。Linux x86_64 と Windows x64 の一人用です。

F9 版では移動を毎秒 60 回判定し、フレーム間の短いボタン入力も記録します。配布版には本編の 388 枚に加え、END 氏のスペルカードコレクションから 29 枚の Another Last Word を収録しています。スペルプラクティスのステージ選択画面で C キーを押すと追加カードの一覧が開きます。X キーで戻ります。

## ダウンロード

[ゲーム本体](https://github.com/KronosXup/Touhou-CTC-LuaSTG/releases/latest)をダウンロードし、書き込み可能なフォルダーに展開してください。初期設定は簡体字中国語です。日本語で遊ぶ場合は次の方法で起動してください。

- Windows x64　`Japanese.cmd` をダブルクリック
- Linux x86_64　`CTC_LANG=ja ./東方夢終劇` を実行

更新前に `save` フォルダーをバックアップしてください。

## ソースからビルド

[追加カード](docs/BUILD.md#another-last-word)には `--scc`、[簡体字版の書体](docs/BUILD.md#f9-完整构建)には `--lettering` でそれぞれの ZIP ファイルを指定します。PowerShell では `-SccZip` と `-Lettering` を使います。

[日本語版 v2.01](https://github.com/danmaq/touhou-ctc-danmakufu/releases/tag/v2.01) の ZIP ファイルを展開せずに用意してください。Python 3.11 以上、Node.js 22.2 以上、Linux では C コンパイラも必要です。Evo はビルド時に取得し、ハッシュを確認します。

```sh
./build.sh /path/to/touhou-ctc_2.01.zip
./build/linux/東方夢終劇
```

```powershell
.\build.ps1 -OriginalZip 'D:\Games\touhou-ctc_2.01.zip'
.\build\windows\Touhou-CTC-Modern.exe
```

再ビルド時は `--output` または `-OutputDir` で新しい出力先を指定します。オフラインでは `--engine-zip` または `-EngineZip` で公式の Evo ZIP を指定してください。[簡体字のリソースフォルダー](docs/BUILD.md#独立简中)は `--zh-hans` または `-ZhHans`、従来の翻訳 ZIP は `--zh` または `-ChineseZip` で指定します。簡体字中国語版を追加した場合も `CTC_LANG=ja` で日本語に戻せます。

方向キーで移動、Shift で低速、Z でショット・決定、X でボム・キャンセル、C で陰陽玉の発射と起爆、Esc で一時停止です。入力とアイテム回収の違いで撃破時刻が変わることがあります。東方弾幕風のセーブデータとリプレイは読み込めません。

読み取り専用になった場合は終了して `save` 全体を退避し、元のファイルを残して `records.dat.bak` を `records.dat` にコピーしてください。書き込みの再試行は F5 です。

[簡体字版の作成手順](docs/BUILD.md#独立简中)に従い、`--fetch` で翻訳データとフォントを取得できます。

[ビルド設定](docs/BUILD.md) · [原作との差異](DIFFERENCES.md) · [クレジット](THIRD_PARTY.md) · [独自部分の MIT ライセンス](LICENSE)
