# Youtmd: Windows capture, recognition, recording and streaming

**1.0.1 is available from the official website; no GitHub Release is created.** Fully extract the ZIP and run **`Youtmd.exe`**. By **ohnobug** · [https://github.com/ohnobug/youtmd_tool](https://github.com/ohnobug/youtmd_tool) · [MIT](../LICENSE).

If optional components are missing, use **安装 / 修复组件** in settings or `Install-Components.cmd`. Components remain inside the app folder without replacing system Python. Installation may need Internet access; recording itself uses Windows Media Foundation rather than FFmpeg. Windows N editions may require Media Feature Pack. The separate Mac edition remains a basic countdown app.

Official website: [https://youtmd.com](https://youtmd.com)

## Download 1.0.1

Downloads are provided on the official website; **no GitHub Release is created**. GitHub continues to host the source.

| Download | Contents |
| --- | --- |
| [Lightweight portable ZIP](https://youtmd.com/downloads/youtmd-tool-1.0.1-windows-x64.zip) | Excludes the OCR runtime. Install local text-recognition components on demand. |
| [Portable ZIP with OCR](https://youtmd.com/downloads/youtmd-tool-1.0.1-windows-x64-ocr.zip) | Includes the local OCR runtime and models for offline recognition. |
| [SHA256 checksums](https://youtmd.com/downloads/SHA256SUMS.txt) | Compare the SHA256 entry for the downloaded ZIP to verify integrity. |

Fully extract the archive, then run `Youtmd.exe`.

## F1 screenshots

Press F1, hover over a window and click its highlighted bounds, or drag a custom region. Temporary editing retains an outside mask, red border and **eight adjustment handles**. The default Move tool moves the selection itself, recropping its new location from the desktop frozen when F1 was pressed. The handles adjust the captured bounds. Double-click or **复制** copies and closes the temporary editor. **保存** saves a PNG and keeps editing available. Only **提取文本** starts local PP-OCR; selecting, moving or saving never automatically invokes it. Edit the result and use **复制全部文本** to copy the text. Escape cancels the current selection or editor.

The toolbar provides move, rectangle, ellipse, arrow, pen, translucent highlight, mosaic, text, eraser, undo/redo, color and stroke width. Pen and text have matching pointers. The eraser restores the current source image's original pixels. Ctrl+Z undoes; Ctrl+Y redoes. Copy/save/OCR use the edited image. Clicking **outside the selection** or choosing **贴到屏幕** completes selection, removes the mask and keeps a pin. Dragging then moves the whole pinned image. Double-clicking it copies without closing it. Clicking outside a pin hides its toolbar; its context menu can show the toolbar or close the image.

The context menu controls toolbar and shadow visibility, zoom, display opacity, rotation/flip/grayscale, clipboard image replacement, position lock and close. Zoom and opacity affect display only: exported images retain source pixel dimensions. The window shadow is excluded from exports and OCR. Image transforms and replacement can be undone.

While selecting with F1, hold **Alt** to see a pixel magnifier, crosshair, desktop coordinates and RGB color. Negative multi-monitor coordinates are retained. While holding Alt, press **Shift** to toggle RGB/HEX and **C** to copy the color. Copying a color does not finish capture or invoke OCR.

![Native screenshot editor with eight handles, dimensions and tools; synthetic content](screenshots/capture-selection-native.png)

## Explicit QR recognition

Choose the toolbar's **二维码** action or **识别二维码** in the image context menu. Recognition uses the bundled offline `QRCodeNative.dll`, without Python or an OCR model. Copy the decoded content, or manually open a supported web link. A QR result never opens a URL automatically. If the DLL is missing, fully extract the app package again.

![Native QR results, copying and manual link opening; synthetic content](screenshots/qr-results-native.png)

## F2 recording

Press F2 to show a default 640×360 recording frame, or restore its last position and size. Use Reselect if you want to draw a new region. Drag its toolbar background to move it, and edges or corners to resize. Click **REC** to start. A persistent red frame marks the captured region. During recording or pause, dragging the header moves the capture origin while preserving video size, file and elapsed time; stop before resizing. The default F2 stops; Ctrl+F2 pauses/resumes. Start, stop and pause bindings can be configured independently. Stopping saves H.264 MP4 and opens the recording list. Pauses are excluded from the recording duration. Recording is currently video-only.

## F3 live viewing

Press F3 to restore the previous streaming region, or use the default size on first use. Drag the toolbar background to move it, and edges/corners to resize. Click **开始推流** on its attached toolbar to start. Capture bounds stay fixed during streaming; stop to adjust again. Copy the full viewing URL on the frame or live settings page and open it on another LAN device. The default F3 stops an active stream; Escape and screenshot cancellation do not stop it. No separate control window appears.

The DLL manages native lighttpd and SRS, with Windows Media Foundation H.264 encoding and project-native RTMP publishing. Each session has a new random viewing path. Old URLs stop working when streaming ends. Select the real LAN address rather than 127.0.0.1. Port 8765 is preferred; an available port is selected if it is already occupied. Windows may ask you to allow lighttpd and SRS network access; the app does not change firewall rules. Web-page HTTP and WebRTC media are separate connections. No public Internet relay or remote-control feature is configured. SRS is pinned to the native Windows v8.0-d3 prerelease; see the current V16 guide for controls and configurable shortcuts.

Defaults are 15 FPS, quality 75 and a 10-viewer cap. The cap can be set to 1–100; actual capacity depends on CPU and network bandwidth. Two simultaneous receiving peers have been tested. One capture/encode pipeline is shared between viewers. Streaming currently sends video without audio.

## Settings and hotkey conflicts

The central **快捷键** page and individual feature pages use synchronized dropdowns for six global actions: screenshot, recording start/stop/pause, and streaming start/stop. Select **停用** to disable a binding. Start/stop for one feature may share a key and toggle according to state; unrelated actions cannot conflict. Local editing actions have separate dropdowns. F12 is reserved by Windows. If another capture app owns a default key, choose a different binding.

Clock position adjustment is above the library and includes **enabled clocks only**. The fullscreen editor and real desktop clock context menus offer **移动到显示器** to move an instance to another monitor. Save commits fullscreen edits; Cancel preserves the original desktop.

Single-click the tray icon to open the workspace, defaulting to the recording list. Repeated clicks reuse the same window. Screenshot lists omit duration; video lists retain it. Double-click an entry, or right-click and choose Open, to use its Windows default app. Both lists provide Open/Open file location/Delete/Properties on right-click and Delete at each row end. Delete asks for confirmation, then moves the file to the Recycle Bin and updates its index. Cancel preserves it; an unsupported/failed safe recycle never falls back to permanent deletion. Properties opens the native Windows dialog. Reveal in Explorer and Refresh remain available. By default, confirming Copy or Pin archives the final image; cancelling an unfinished selection adds no entry. Turn off **自动保存截图到列表** in screenshot settings to disable that. Manually saved edits are also indexed. Right-click the tray for settings, capture, recording or desktop streaming. All three action labels show their current saved hotkeys and omit disabled keys.

## IM file sharing in the browser

The native **IM文件共享** page selects a folder, controls the HTTP service and upload permission, and provides the full URL. **Chat exists on the web page, not in a native chat client.** Other LAN devices open the link to browse, preview, download and chat. Check **允许上传** to allow browser uploads; there is no fixed file size cap, with no overwrite. Progress, percentage and transferred bytes are shown. Toggling uploads while running leaves chat and downloads available.

The native **开启聊天** (Enable chat) checkbox defaults to on. Turning it off hides the panel and chat entry points, makes files full width, and rejects text/chat attachments. Browsing, downloads and permitted ordinary uploads continue. Hot enable restores chat without restarting the service or clearing its current history.

When enabled, collapse the sidebar with its header action and expand it using Chat in the file tools. Phones can also use the Files/Chat switch. The browser remembers its sidebar display preference; new messages show a badge without forcing it open. Collapsing the UI does not disable chat on the source machine.

A single topbar contains the upload action, permission status and **扫码打开** (Open by QR). The page fills the available viewport; files and chat scroll independently, with a Files/Chat switch on phones. Single-click a folder, press Enter, or choose Open from its context menu; breadcrumbs show the current path. Small file/folder icons leave room for image thumbnails.

Use the chat **文件** (File) button or drop files into chat to send real attachments. Progress, failures and explicit retry are shown; a successful message contains the original filename, size and download link. Receiving must be allowed. There is no fixed file size cap; the no-overwrite rule applies. Disabling uploads aborts incomplete sends; re-enabling does not automatically resume/replay them. Text chat and existing downloads continue.

The page automatically assigns a random visitor number. Users may change their nickname; only nickname and chat-panel display preferences are stored in same-origin `localStorage`, with a memory fallback when storage is unavailable. Messages and credentials are not persisted in browser storage. Enter sends, Shift+Enter inserts a newline. Nicknames accept 24 Unicode codepoints and messages 1000.

Refresh reloads the current service session's latest 200 messages. New messages do not pull users away from older content; a new-message button returns to the latest message. Connection failures retry with status feedback. Failed sends retain their draft and are never automatically replayed.

New sharing configurations prefer `192.168.*`, `172.16–31.*`, `10.*`, other valid IPv4 addresses, `0.0.0.0`, then loopback. Explicitly saved manual choices are retained. The sharing URL is directly **`http://local-IP:port/`**, with no random/fixed path or access suffix. Edit the complete local IPv4/port address and press Enter in the address field, or click **复制** (Copy) to submit and copy it. A preview appears before starting, but connections require the service to be on. Network/IP/port changes require copying the current address again. A restart clears chat and rotates send credentials. If the URL is unchanged, the old page offers Refresh; otherwise reopen the new URL.

The native IM page shows its sharing-home QR directly in the service card; click the image to enlarge it. A pending address edit leaves the QR on the applied URL until Enter or Copy submits it successfully. The web topbar uses the current directory instead, displaying its full address and Copy. Connect the phone to the same LAN before scanning. Use Close, Escape or the backdrop to dismiss the dialog. QR generation stays local, without an external QR service.

![Browser-only file sharing and chat attachments; synthetic example](screenshots/im-share-desktop.png)

![Mobile chat and attachments; synthetic example](screenshots/im-share-mobile.png)

![QR for the current web directory; synthetic example](screenshots/im-share-qrcode.png)

## Start at sign-in and portable data

**帮助与关于 → 启动设置 → 开机启动** is off by default. Enable it and save to start in the background when the current Windows user signs in. No administrator rights are required and settings do not open automatically. After moving the portable folder, open settings and save to update the enabled startup path.

With `portable.ini` beside the executable, settings and the media index use `data/config.json`; default media folders are `screenshots` and `recordings`. Keep the complete folder when moving. Existing nonportable installations retain their original directories. See the [full guide](V16使用说明.md).
