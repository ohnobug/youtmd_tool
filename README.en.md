# Youtmd · Native Windows desktop tools

Portable screenshots, recording, desktop streaming, IM file sharing, cursor themes and desktop clocks. The current version is **1.1.7**, available from the official website and GitHub Releases. The source repository is `youtmd_tool`.

Official website: [https://youtmd.com](https://youtmd.com)

By **ohnobug** · [https://github.com/ohnobug/youtmd_tool](https://github.com/ohnobug/youtmd_tool)

It uses Lazarus / Free Pascal, native LCL controls and Canvas in a compact 720 × 540 logical-pixel window. No WebView2 or Electron is required. Fully extract the ZIP and run **`Youtmd.exe`**. The UI supports Simplified Chinese, Traditional Chinese, English, Russian, Spanish, Japanese and Arabic. The [illustrated guide](docs/V16使用说明.md) is Chinese; [capture instructions](docs/CAPTURE.en.md) are also available in English. Both guides have offline HTML versions in the ZIP.

Ongoing development and test updates use the `dev` branch.

New sharing configurations prefer local `192.168.*` addresses, then `172.16–31.*`, `10.*`, other valid IPv4 addresses, the all-interface listener `0.0.0.0`, and loopback. Explicitly saved choices are retained.

## Download 1.1.7

Downloads are provided on the official website and [GitHub Releases](https://github.com/ohnobug/youtmd_tool/releases/tag/v1.1.7). Development continues on the dev branch.

| Download | Contents |
| --- | --- |
| [Lightweight portable ZIP](https://youtmd.com/downloads/youtmd-tool-1.1.7-windows-x64.zip) | Excludes the OCR runtime. Install local text-recognition components on demand. |
| [Portable ZIP with OCR](https://youtmd.com/downloads/youtmd-tool-1.1.7-windows-x64-ocr.zip) | Includes the local OCR runtime and models for offline recognition. |
| [SHA256 checksums](https://youtmd.com/downloads/SHA256SUMS.txt) | Compare the SHA256 entry for the downloaded ZIP to verify integrity. |

Version 1.1.7 uses `Youtmd.exe` and an original stacked-window and sparkle image logo. Extract the complete archive before running.

The lightweight ZIP includes SRS for offline desktop streaming; only the installed OCR runtime and weights are omitted. A live-stream access key may be left blank to use the root URL. Clearing, saving, copying or starting never generates a key automatically; use **Random** explicitly when needed.

Right-click a completed recording and choose **Convert to GIF…** to preview the video, select a clip, preserve its aspect ratio, and choose frame rate, palette size, dithering and looping. Export runs in the background and can be cancelled; Windows Media Foundation and WIC provide decoding and GIF encoding without FFmpeg. Original videos and existing output files are preserved. Click a pinned image to show its eight resize handles; they hide when it loses focus, while copying retains the original pixels.

Only one unfinished screenshot session is allowed at a time. Repeated capture shortcuts are ignored until copying, closing, cancelling or pinning ends editing. Selection dragging uses the frozen desktop image on a fixed canvas; its toolbar hides during movement and returns on release.

Single-click the tray icon to open the workspace. The ten sidebar pages cover recordings, screenshots, capture settings, recording settings, desktop streaming, file sharing, cursor themes, desktop clocks, hotkeys and help.

- **F1:** hover and click to select a window, or drag a custom region. In temporary editing, the default Move tool moves the selection and recrops its new location from the frozen desktop. Eight red handles adjust its bounds. Double-click to copy and close; click outside the selection or choose Pin to screen to keep a pin. A pinned image then moves as a whole, and double-clicking copies it without closing it. Clicking outside a pin hides its toolbar. OCR and QR recognition run only when requested; links never open automatically.
- **F2:** show a default 640×360 recording frame, or restore its last position and size, then click REC. Reselect remains available. Press F2 again while recording to stop, or Ctrl+F2 to pause/resume. Start, stop and pause bindings are independently configurable.
- **F3:** restore the last streaming region and click Start; press F3 while streaming to stop. Viewers open the complete URL in a browser. Multiple viewers and a configurable limit are supported.
- **IM file sharing:** native Free Pascal HTTP with directory browsing, thumbnails, downloads, optional drag-and-drop uploads and live LAN chat. Check **允许上传** (Allow uploads) to enable uploads (no fixed file size cap, no overwrite; progress, percentage and transferred bytes shown). The shared folder has a Copy button; its text stays selectable and read only while the service runs. Stop the service to change folders. Upload permission can change while running without changing the address, downloads or chat.
- **开启聊天** (Enable chat) is on by default in the native service page. Turning it off hides all chat controls and makes files full width while browsing/downloads and permitted ordinary uploads continue. Hot enable restores chat. When enabled, collapse the desktop sidebar and use Chat in the file toolbar to expand it; the browser remembers this UI preference without changing the server setting. New messages never force it open.
- The web page fills the available viewport, with independent file/chat scrolling and a Files/Chat switch on phones. The single topbar contains upload status/actions and **扫码打开** (Open by QR). Click a folder once, press Enter, or choose Open from its context menu; breadcrumbs show the current directory. Small file icons preserve room for image thumbnails.
- Send real files through the chat File button or by dropping into chat. Upload progress and explicit retry are shown. Receiving must be enabled; there is no fixed file size cap, and the no-overwrite policy applies. File messages download the original bytes.
- The native IM page displays the sharing-home QR inline in its compact service card; click it to enlarge. Unsubmitted address edits do not change that QR. The web topbar generates a QR for its current directory and offers the complete URL and Copy. Other devices must be on the same LAN.
- The page assigns a random visitor number automatically. Users may change their nickname; only nickname and chat-panel display preferences are kept in same-origin `localStorage`, with an in-memory fallback if storage is blocked. Chat shows the session's last 200 messages. A service restart starts a fresh conversation; an old page offers Refresh to obtain current send credentials.
- Sharing previews **`http://local-IP:port/`** before starting. Set an optional access key or generate one to use **`http://local-IP:port/key/`**. Enter or Copy applies the edited local address/key and updates its QR; Save also persists it. Active key changes preserve files and chat while new requests require the new URL. `127.0.0.1` is local-only; `0.0.0.0` is a listening setting, not a viewer address.
- Streaming supports interface selection without stopping the running publisher and an editable or randomly generated public access key. Key edits apply at the next start. The toolbar can automatically hide and reappear at the capture region's top edge; start/stop and close are centered, with Copy URL on the right. Optional browser control is off by default and permits one controller, with pressed inputs released on revocation, stop or disconnect.
- 25 cursor themes, 17 roles, adjustable hotspots and scale, native ANI waiting animation, and restoration on exit.
- 36 clock styles with multiple independent instances, work/income schedules excluding lunch, time zones/DST, monitor placement, locking and click-through.

Use Adjust desktop position above the clock library to edit **enabled clocks only**. Select and drag clocks, or use the eight handles to resize proportionally (60–200%). The context menu can configure, lock, enable click-through, delete or move a clock to another monitor. Save applies the draft; Cancel preserves the desktop. The real desktop clock menu also provides Move to monitor. A clock card's checkbox selects and toggles it in one click.

Six global actions—screenshot, recording start/stop/pause and streaming start/stop—use synchronized dropdowns on the central hotkey page and individual feature pages. Choose Disabled to remove a binding. Start/stop for the same feature may share one key and toggle by state; unrelated actions cannot conflict. Local editor actions have separate dropdowns.

Chat is provided **only on the sharing web page**; the native window controls the service. **帮助与关于 → 启动设置 → 开机启动** is off by default. Enable and save it to start in the background at the current user's Windows sign-in, without opening settings or requiring administrator rights. After moving the portable folder, open settings and save to update the enabled startup path.

The workspace has one reusable window. Screenshot lists omit duration; recording lists retain it. Both lists offer Open, Open file location, Delete and Windows Properties on right-click, plus a Delete action at the end of each row. Deletion requires confirmation and moves the file to the Recycle Bin before updating the index. A failed safe recycle leaves the file/entry intact; it never falls back to permanent deletion. During recording or pause, drag the frame's header to move the capture region without changing video size, output file or elapsed time.

Shared file lists automatically check for changes from other browsers while visible. Updates preserve search, view mode, scroll position and chat drafts, and remain active when source chat is disabled.

Settings show the current page first, then prepare other pages in idle batches. Later switches reuse page instances, native controls and cached images. Clocks and service state remain live, and file data refreshes on demand.

Minimize preserves the normal taskbar window; select it in the taskbar or use the tray icon to restore. Closing settings leaves the tool running in the tray. Restoring also repaints cached labels, images and previews.

Choose **Help & about → Language** to follow Windows or select Simplified Chinese, Traditional Chinese, English, Russian, Spanish, Japanese or Arabic. Save to update the native interface immediately, including cached pages, menus and window titles. Running services continue. The current development interface uses **Youtmd** in every language. The preference is stored as `application.language` in the same JSON configuration; personal paths, labels and other settings are preserved. See [language settings](docs/I18N.md).

![Native Windows workspace](docs/screenshots/v16-recordings.png)
![Recording frame](docs/screenshots/recording-frame-v5.png)
![Desktop clocks](docs/screenshots/v16-clock.png)
![IM file sharing, current path and chat attachments; synthetic example](docs/screenshots/im-share-desktop.png)
![Mobile chat with attachments; synthetic example](docs/screenshots/im-share-mobile.png)
![QR for the current web directory; synthetic example](docs/screenshots/im-share-qrcode.png)

Recording and streaming encode through **Windows Media Foundation**, without external FFmpeg/ffprobe executables. Metadata uses the system SourceReader. Windows N editions may require the optional Media Feature Pack. Native RTMP publishing feeds SRS; native HTTP/WebSocket and optional SRS provide browser WebRTC under native DLL control. SRS is pinned to the native Windows `v8.0-d3` (8.0.74 prerelease), with no WSL or Docker requirement. Local PP-OCR uses an optional C++ DLL and ONNX Runtime with unchanged PP-OCRv4 weights. Python, pip, NumPy and Pillow are not runtime dependencies. Recording can capture system audio, a microphone or both; it is silent by default. Desktop streaming currently shares video only.

QR recognition uses the bundled offline `QRCodeNative.dll` without Python. Copy a decoded result or manually open a supported web link. Local PP-OCR remains a separate optional component.

Portable packages include `portable.ini`: one `data/config.json` holds settings and the media index, with default `screenshots` and `recordings` folders beside the executable. Keep these folders when moving or upgrading. Existing installs without the marker retain their AppData preferences and migration backups. See [portable details](docs/PORTABLE.md).

Build on Windows x64 with Lazarus 4.8 / FPC 3.2.2:

```powershell
.\build.ps1 -LazarusDir 'D:\lazarus' -Test
.\package-release.ps1 -Version '1.1.7'
# Optional complete offline runtime:
.\package-release.ps1 -Version '1.1.7' -FullRuntime
# Compatible NoOCR alias: includes SRS, same installed components as Lite:
.\package-release.ps1 -Version '1.1.7' -NoOCR
```

The default tests use synthetic images and isolated offscreen hosts; they do not replace system cursors or attach test clocks to Explorer. Legacy desktop-capture, system-cursor and Explorer checks require the explicit `-Test -InteractiveEffects` option and an idle test desktop. Production units and synthetic-capture test units are built separately.

The separate [Mac basic edition](docs/macOS使用说明.md) remains under `macos/`; this V16 migration targets Windows first.

Own source code is [MIT](LICENSE). Third-party components and supplied artwork retain their own terms; see [notices](THIRD_PARTY_NOTICES.md).
