# 本机直播停帧调试证据（2026-12-09）

本轮确认了一个观看端缺陷：WebRTC transport 仍为 `connected` 时，视频帧可以停止，而旧 reader 持续显示最后一帧、不重新连接。故障注入红绿测试已证明新媒体进度 watchdog 能识别并恢复这一情形。**尚未复现用户原始 native 采集/编码停止的诱因，不能宣称已经找到该诱因。**

## 生产改动范围

- `src/nativelivepublisher.pas`：检查 GetDC、CreateCompatibleDC、CreateDIBSection/像素指针和 SelectObject 的失败；显式调用 Windows.BitBlt；在 GDI 绘制完成后、CPU 的 BGRA→NV12 读取前调用 GdiFlush。
- reader 的媒体进度 watchdog、观看页布局由主 Agent 独立实现，本报告仅记录其集成验证。
- 没有增加生产 Info 计数器、自动重启 encoder、放宽 SRS 超时或后台重试 publisher。

GdiFlush 是 API 契约修补。Microsoft 的 [CreateDIBSection 说明](https://learn.microsoft.com/en-us/windows/win32/api/wingdi/nf-wingdi-createdibsection)要求任何直接像素指针访问都应先同步 GDI 写入；但本机有/无 flush 各 1000 帧的 own-memory DIB 探针均没有观察到 stale RGB/NV12，因此不能将缺少 flush 认定为用户停帧的已证根因。

## 连续采集与媒体链检查

| 检查 | 实际结果 | 证据 |
| --- | --- | --- |
| Own-memory DIB→真实 BGRAtoNV12→MF H.264→RTMP→SRS→两端 Chrome，1920×1032、15 FPS、60 秒 | 双端持续解码；20 秒刷新一端后继续。12 次采样双方像素灰度范围均 20..224，末端分别 602/932 已解码帧 | `lib/live-freeze/dib-browser-run.log` |
| 实际 GetDC(0)→自建 640×360 窗口精确 ROI→相同媒体链、30 秒 | 双端解码，15 秒刷新一端后继续，末端 227/466 帧，双方灰度范围 34..189 | `lib/live-freeze/window-browser-run3.log` |
| 有/无 GdiFlush own-memory 探针，各 1000 帧 | stale RGB=0、stale NV12=0；未复现数据可见性问题 | `lib/live-freeze/gdi-flush-run.log` |

自建窗口测试只展示自己生成的灰色图案，不激活窗口，不发送输入，不操作剪贴板，不存储截图/录像。每帧采集前要求窗口可见、未最小化、尺寸和 ROI 完全相同，并验证九个窗口命中点；检查失败立即中止。首两次原型安全中止，未算通过；随后声明 PMv2 DPI 并维持测试窗口本身的 NOACTIVATE topmost 后完成。此策略只属于测试，不加入产品。

## 停帧红绿对照

使用实际 `viewer.html`，媒体为 own-memory 图案。仅影子 DLL 的 fault injection 暂停视频 access unit 发送，并持续写编码时间 heartbeat，证明 encoder 仍在产出。HTTP、SRS、WebRTC 和网页代码均实际运行。

| 版本 | 暂停期间 | 恢复后 |
| --- | --- | --- |
| 基线 reader：Git `6b3c523:web/reader.js`，仅通过测试浏览器 route 替换 JS | 暂停 17 秒后仍 `connected`，frames 固定 40、画面灰度固定 83、peer 数仍 1；HTTP 200、编码 heartbeat 继续递增 | 恢复发送后同一个 peer 恢复移动像素 139→34→139。确认旧 reader 不会主动恢复停帧 |
| 当前 reader：媒体进度 watchdog | 同样的已连接媒体停更触发 `retrying`；HTTP 和编码 heartbeat 仍正常 | 建立第二个 peer，实际解码 47 帧，移动像素 125→20→132，页面回到 `playing` |

证据：`lib/live-freeze/stall-baseline2.log`、`lib/live-freeze/stall-current2.log`。双方 cleanup 均通过：关闭浏览器子进程 job、WHEP lease、原生 host、SRS 和 HTTP listener。

### SRS 5 秒超时导致的初次测试中止

首轮直接丢弃所有 access unit，旧 reader 的 17 秒在线停帧现象已出现，但恢复时 RTMP 报连接已断开，故整轮未算通过。[SRS v8.0-d3 官方配置](https://raw.githubusercontent.com/ossrs/srs/v8.0-d3/trunk/conf/full.conf)说明 publisher `normal_timeout` 默认 5000 ms。

最终 fixture 没有修改生产或测试 SRS 超时，而是在暂停期间发送相同 AVC sequence header 并 Pump RTMP，保留发布连接、禁止视频 access unit。这些 header 不产生解码帧，故可以单独验证 reader 的媒体进度恢复。该 fault injection 只存在于复制到 `lib` 的影子源码；不属于生产媒体行为，也不能说明用户环境中存在相同诱因。

## 可复现的入库测试

- `tests/live_capture_pipeline_tests.py`：独立复制当前源码、用 `-B -Scghi -O- -O1` 构建影子 DLL；默认只用内存 DIB，`--owned-window` 才显式显示自建测试窗口。所有 HTTP fixture 只绑定 loopback。
- `tests/live_capture_pipeline_browser.cjs`：两端真实 Chrome，解码帧/字节/时间及像素变化、刷新重新加入、lease 清理。
- `tests/live_capture_stall_browser.cjs`：实际 viewer 和 baseline/current reader 的 sender-gap 对照。测试限定自己的 pause 文件，不引入生产 endpoint。

两种源 fixture 均编译通过；baseline/current 停帧场景已直接用上述入库脚本运行通过。长媒体链与屏幕 ROI 连续测试的原型日志保留于 `lib/live-freeze`。这些集成测试耗时较长，需要本机 FPC、SRS、Node、Chrome 和已有 Playwright 依赖，暂不加入默认安全 GUI suite。

```powershell
# 使用本机开发 Python；不是正式运行依赖。
$testPython = 'lib/installed-app-backup/20261208-115114-native-ocr/runtime/python/python.exe'
& $testPython tests/live_capture_pipeline_tests.py --seconds 60
& $testPython tests/live_capture_pipeline_tests.py --owned-window --seconds 30
& $testPython tests/live_capture_pipeline_tests.py --seconds 30 --stall-reader baseline --baseline-ref 6b3c523
& $testPython tests/live_capture_pipeline_tests.py --seconds 30 --stall-reader current
```

测试不启动/替换用户 app，不读取其访问密钥，不修改用户配置，不停止其录制。所有测试窗口与服务已清理，GUI 时段已释放。本轮仅交付本机调试候选依据，未发布或上线。
