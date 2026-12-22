# 测试

安装 LuaJIT，在仓库根目录运行。Windows 构建目录也可在 Linux 下检查 Lua 层，窗口、输入和音频需另在目标平台实测。测试使用临时进度和合成输入。

```sh
python3 -B -m unittest discover -s tests -p '*_test.py'
python3 -B tests/run.py build/linux
python3 -B tests/run.py build/linux --only language inyan collection progress replay exit
```

默认检查所有已安装语言。用 `--workers` 调整并行度，用 `--luajit` 指定解释器。

独立简中另核对各字号的字表、英数字图、对白间距、符卡练习缩放、实际符名与选机栏，以及未替换的第五面标题。 桌面和网页按文件校验数字排版规则，修改 `src/numerals.lua` 后需同步核对导入。

装有 SCC 时，`--only scc` 检查每张追加卡的入口、切入、结算及记录隔离，并覆盖 409 双人交接和 417 耐久。

`--only f9 f9_pickup` 检查四机体的短按、松键、收点和录像标记。`--only practice_end spellhit` 检查击破、超时、练习失败与碰撞点淡出。

## 回放对照

Linux 需 `libxxhash.so.0`。第一个目录录制，第二个目录播放，最后一个是新建的结果目录。两个版本都使用本机 LuaJIT。

```sh
python3 -B tests/cross.py build/linux build/windows build/check-129 --one 129
python3 -B tests/cross.py build/linux build/windows build/check-full --workers 4
```

默认按 F9 规则录制。与早期源码对照时，使用 `--legacy-input` 录旧规则，播放时仍按录像头选择规则。可用 `--mode main extra stage spell` 选择范围。完整模式检查四机体的主线、EX、PH、分面和符卡练习，分别启用正常判定和测试免伤。逐帧比较关键状态和物件摘要，免伤条件不写进录像。

## 画面

把 `tests/native.lua` 和 `tests/matrix.lua` 放进独立游戏副本的 `tests/`。新建 `shots/`，在副本中运行。

```sh
SDL_AUDIODRIVER=dummy CTC_TEST_MUTE=1 CTC_TEST_STAGE=0 CTC_TEST_PLAYER=3 \
CTC_TEST_ROUTE=2 CTC_TEST_KEY=32 CTC_TEST_MODE=0 CTC_TEST_FRAMES='250 700 986' \
CTC_TEST_DIR=shots ./東方夢終劇
```

检查三张截图和 `engine.log`。无桌面时可尝试 `SDL_VIDEODRIVER=offscreen`。
