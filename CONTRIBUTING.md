# 参与开发

只改转译器或构建工具时，可先用合成数据检查，无需游戏资源。字图测试需要[制字依赖](docs/BUILD.md#独立简中)。

```sh
python3 -I -B -m unittest discover -s tests -p '*_test.py'
```

| 修改内容 | 位置 | 验证方法 |
| --- | --- | --- |
| 脚本解析与代码生成 | `tools/compiler.py`、`patches/` | 从日文原包重新构建，再跑相应玩法测试 |
| 输入、战斗、存档、录像 | `src/` | 用临时进度跑[专项及回放对照](docs/TESTING.md) |
| 简中 | [译文映射](locales/zh-Hans/README.md)、`tools/thbwiki.py` | 核对日文原句、译文出处、换行和实际字号 |
| 简中字图 | `tools/zh_bitmap.py`、`tools/zh_headings.py` | 检查姓名、双行对白、标题左侧装饰和 PH 英文副标题 |
| 渲染 | `src/gfx.lua`、`src/screen.lua` | 同一场景比较 640×480 和 1280×960 |

修改生成结果时，请改生成器或补丁，保证下一次干净构建仍能复现。

反馈问题时写明系统、构建版本、语言、机体、难度、路线，以及能复现问题的最短操作。贴日志前删去用户名和个人路径。

提交前检查 `git diff --cached`。原包、字体文件、字图、译文快照、生成的 Lua、存档、录像和日志留在本机。引用外部内容时在[第三方说明](THIRD_PARTY.md)里注明来源和适用许可。

F9 的运行层在 `src/`，转译补丁在 `patches/`，追加卡导入在 `tools/scc.py`。修改后从空目录重建，执行[回放对照](docs/TESTING.md#回放对照)。
