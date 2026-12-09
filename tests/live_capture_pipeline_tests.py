"""Native RGB capture -> NV12 -> MF H264 -> RTMP -> SRS -> two Chrome receivers.

Run manually; this is a long integration/diagnostic, not a default GUI test.
The default uses only a memory DIB (1920x1032), never the desktop. --owned-window
explicitly creates a nonactivating 640x360 pattern window and captures ONLY its
exact rectangle. A shadow publisher checks all nine own-window hit points before
every screen BitBlt, aborting if it is hidden, moved, minimized or covered. No
screenshots/video are written, no input is sent and no clipboard APIs are used.

The shadow DLL is compiled from the current sources with production O1 flags.
Only its source fixture and loopback HTTP bind differ; MF/RTMP/SRS are real. This
checks continuous decoded pixels and refresh, not merely increasing timestamps.
It does not establish the cause of an unreproduced user freeze.

Requirements: FPC, runtime/live/srs.exe, the existing local Playwright dependency,
Node and Chrome. No downloads, Python runtime dependency or production app launch.
Examples:
  python tests/live_capture_pipeline_tests.py --node <node.exe>
  python tests/live_capture_pipeline_tests.py --owned-window --seconds 30 --node <node.exe>
"""
import argparse
import asyncio
import ctypes as C
from ctypes import wintypes as W
import json
import os
from pathlib import Path
import shutil
import socket
import subprocess
import time

ROOT = Path(__file__).resolve().parents[1]


def replace_once(text, old, new):
    assert text.count(old) == 1, "Production fixture anchor changed: " + old[:80]
    return text.replace(old, new)


def build_fixture(base, owned_window, compiler):
    source = base / "src"
    source.mkdir(parents=True)
    for item in (ROOT / "src").iterdir():
        if item.is_file():
            shutil.copy2(item, source / item.name)
    publisher = source / "nativelivepublisher.pas"
    text = publisher.read_text(encoding="utf-8")
    if owned_window:
        text = replace_once(text, "Result:='desktop'", "Result:='fixture-own-window'")
        text = replace_once(text, "function NativeLiveCaptureSource:string;\nbegin", """
procedure CheckOwnFixtureWindow(const R:TRect);
var W:HWND;Actual:TRect;P:TPoint;X,Y:Integer;
begin
  W:=HWND(StrToQWordDef(SysUtils.GetEnvironmentVariable('OWC_OWN_CAPTURE_WINDOW'),0));
  if(W=0)or not Windows.IsWindowVisible(W)or Windows.IsIconic(W)or
    not Windows.GetWindowRect(W,Actual)then raise Exception.Create('Own fixture window is not visible');
  if(Actual.Left<>R.Left)or(Actual.Top<>R.Top)or(Actual.Right<>R.Right)or
    (Actual.Bottom<>R.Bottom)then raise Exception.Create('Fixture ROI must exactly match its own window');
  for Y:=0 to 2 do for X:=0 to 2 do begin
    P.X:=R.Left+1+(R.Right-R.Left-3)*X div 2;
    P.Y:=R.Top+1+(R.Bottom-R.Top-3)*Y div 2;
    if Windows.WindowFromPoint(P)<>W then raise Exception.Create('Own fixture window is covered; capture aborted');
  end;
end;
function NativeLiveCaptureSource:string;
begin""")
        text = replace_once(text, "if not Windows.BitBlt(MemoryDC",
                            "CheckOwnFixtureWindow(FBounds);\n      if not Windows.BitBlt(MemoryDC")
    else:
        text = replace_once(text, "{$ifdef OWC_SYNTHETIC_CAPTURE}X,Y:Integer;{$endif}",
                            "{$ifdef OWC_SYNTHETIC_CAPTURE}X,Y:Integer;SourceBitmap,SourcePrevious:HBITMAP;"
                            "SourcePixels:Pointer;Grey,Color:DWORD;{$endif}")
        text = replace_once(text,
            "SetLength(YUV,Width*Height*3 div 2);FillChar(YUV[Width*Height],Width*Height div 2,128);", """
    FillChar(BI,SizeOf(BI),0);BI.bmiHeader.biSize:=SizeOf(BI.bmiHeader);
    BI.bmiHeader.biWidth:=Width;BI.bmiHeader.biHeight:=-Height;BI.bmiHeader.biPlanes:=1;
    BI.bmiHeader.biBitCount:=32;BI.bmiHeader.biCompression:=BI_RGB;
    ScreenDC:=Windows.CreateCompatibleDC(0);
    SourceBitmap:=Windows.CreateDIBSection(ScreenDC,BI,DIB_RGB_COLORS,SourcePixels,0,0);
    if(ScreenDC=0)or(SourceBitmap=0)or(SourcePixels=nil)then RaiseLastOSError;
    SourcePrevious:=Windows.SelectObject(ScreenDC,SourceBitmap);
    MemoryDC:=Windows.CreateCompatibleDC(ScreenDC);
    Bitmap:=Windows.CreateDIBSection(ScreenDC,BI,DIB_RGB_COLORS,RGB,0,0);
    if(MemoryDC=0)or(Bitmap=0)or(RGB=nil)then RaiseLastOSError;
    OldBitmap:=Windows.SelectObject(MemoryDC,Bitmap);
    FillChar(RGB^,Width*Height*4,0);SetLength(YUV,Width*Height*3 div 2);""")
        text = replace_once(text,
            "for Y:=0 to Height-1 do for X:=0 to Width-1 do YUV[Y*Width+X]:=16+((X div 8+Y div 8+Frame*3)mod 220);", """
      // Synchronize before overwriting the source DIB used by the previous blit.
      if not Windows.GdiFlush then RaiseLastOSError;
      Grey:=20+(Frame*7)mod 210;Color:=Grey or(Grey shl 8)or(Grey shl 16);
      for Y:=0 to Height-1 do for X:=0 to Width-1 do
        PCardinal(PtrUInt(SourcePixels)+(Y*Width+X)*4)^:=Color;
      if not Windows.BitBlt(MemoryDC,0,0,RequestedW,RequestedH,ScreenDC,0,0,
        SRCCOPY or $40000000)then RaiseLastOSError;
      if not Windows.GdiFlush then RaiseLastOSError;
      BGRAtoNV12(RGB,@YUV[0],Width,Height);""")
        text = replace_once(text, "if ScreenDC<>0 then ReleaseDC(0,ScreenDC);", """
      {$ifdef OWC_SYNTHETIC_CAPTURE}
      if SourcePrevious<>0 then Windows.SelectObject(ScreenDC,SourcePrevious);
      if SourceBitmap<>0 then Windows.DeleteObject(SourceBitmap);
      if ScreenDC<>0 then Windows.DeleteDC(ScreenDC);
      {$else}if ScreenDC<>0 then ReleaseDC(0,ScreenDC);{$endif}""")
        text = replace_once(text, "MFActive:=False;TimerActive:=False;",
                            "MFActive:=False;TimerActive:=False;{$ifdef OWC_SYNTHETIC_CAPTURE}"
                            "SourceBitmap:=0;SourcePrevious:=0;SourcePixels:=nil;{$endif}")
    publisher.write_text(text, encoding="utf-8")
    if getattr(build_fixture, "pause_packets", False):
        # Keep SRS's normal 5-second publisher timeout intact. Sending identical
        # AVC sequence headers keeps RTMP alive without producing decoded video.
        # Expose only the disposable shadow unit's private helper for this fault.
        rtmp = source / "nativertmp.pas"
        rtmp.write_text(replace_once(rtmp.read_text(encoding="utf-8"),
            "  private\n    FSocket:TSocket", "  public\n    FSocket:TSocket"), encoding="utf-8")
        text = replace_once(text,
            "procedure TNativeLivePublisher.Packet(const Data:RawByteString;Time100NS:Int64);\nbegin",
            "procedure TNativeLivePublisher.Packet(const Data:RawByteString;Time100NS:Int64);\n"
            "var PauseFile:string;Heartbeat:TFileStream;\nbegin")
        text = replace_once(text, "if not Terminated then FPublisher.SendAccessUnit(Data,Time100NS);", """
  if not Terminated then begin
    PauseFile:=SysUtils.GetEnvironmentVariable('OWC_PAUSE_PUBLISH_FILE');
    if(PauseFile<>'')and SysUtils.FileExists(PauseFile)then begin
      // Test-only: prove encoding still advances while RTMP access units stop.
      Heartbeat:=TFileStream.Create(PauseFile+'.encoded',fmCreate);
      try Heartbeat.WriteBuffer(Time100NS,SizeOf(Time100NS));finally Heartbeat.Free;end;
      FPublisher.SendConfiguration(DWORD(QWord(Time100NS)div 10000));
      FPublisher.Pump(0);
    end else FPublisher.SendAccessUnit(Data,Time100NS);
  end;""")
        publisher.write_text(text, encoding="utf-8")
    bridge = source / "srsbridge.pas"
    bridge.write_text(replace_once(bridge.read_text(encoding="utf-8"),
        "A.sin_addr.S_addr:=INADDR_ANY", "A.sin_addr.S_addr:=htonl(INADDR_LOOPBACK)"), encoding="utf-8")
    units = base / "units"
    binary = base / "bin"
    units.mkdir()
    binary.mkdir()
    command = [str(compiler), "-B", "-Scghi", "-O-", "-O1", "-gl", "-Mobjfpc", "-Sh",
               "-Fu" + str(source), "-FU" + str(units), "-FE" + str(binary), "-oCaptureFixture.dll"]
    if not owned_window:
        command.append("-dOWC_SYNTHETIC_CAPTURE")
    command.append(str(ROOT / "native/DesktopLive.lpr"))
    with (base / "build.log").open("wb") as output:
        subprocess.run(command, cwd=ROOT, stdout=output, stderr=subprocess.STDOUT, check=True)
    return binary / "CaptureFixture.dll"


class PatternWindow:
    """Only --owned-window creates a visible window; all show calls NOACTIVATE."""
    left, top, width, height = 40, 40, 640, 360

    def __init__(self):
        self.hwnd = None
        self.atom = 0
        self.old_environment = os.environ.get("OWC_OWN_CAPTURE_WINDOW")
        self.user = C.WinDLL("user32", use_last_error=True)
        self.gdi = C.WinDLL("gdi32", use_last_error=True)
        self.kernel = C.WinDLL("kernel32", use_last_error=True)
        self.user.SetProcessDpiAwarenessContext.argtypes = [W.HANDLE]
        assert self.user.SetProcessDpiAwarenessContext(W.HANDLE(-4)), C.get_last_error()
        result_type = C.c_ssize_t
        wndproc = C.WINFUNCTYPE(result_type, W.HWND, W.UINT, W.WPARAM, W.LPARAM)

        class WindowClass(C.Structure):
            _fields_ = [("style", W.UINT), ("proc", wndproc), ("cls", C.c_int), ("wnd", C.c_int),
                        ("instance", W.HINSTANCE), ("icon", W.HANDLE), ("cursor", W.HANDLE),
                        ("brush", W.HBRUSH), ("menu", W.LPCWSTR), ("name", W.LPCWSTR)]

        self.user.DefWindowProcW.argtypes = [W.HWND, W.UINT, W.WPARAM, W.LPARAM]
        self.user.DefWindowProcW.restype = result_type
        self.user.RegisterClassW.argtypes = [C.POINTER(WindowClass)]
        self.user.UnregisterClassW.argtypes = [W.LPCWSTR, W.HINSTANCE]
        self.user.CreateWindowExW.argtypes = [W.DWORD, W.LPCWSTR, W.LPCWSTR, W.DWORD,
            C.c_int, C.c_int, C.c_int, C.c_int, W.HWND, W.HMENU, W.HINSTANCE, W.LPVOID]
        self.user.CreateWindowExW.restype = W.HWND
        self.user.SetWindowPos.argtypes = [W.HWND, W.HWND, C.c_int, C.c_int, C.c_int, C.c_int, W.UINT]
        self.user.GetDC.argtypes = [W.HWND]
        self.user.GetDC.restype = W.HDC
        self.user.ReleaseDC.argtypes = [W.HWND, W.HDC]
        self.user.DestroyWindow.argtypes = [W.HWND]
        self.user.GetForegroundWindow.restype = W.HWND
        self.user.WindowFromPoint.argtypes = [W.POINT]
        self.user.WindowFromPoint.restype = W.HWND
        self.user.FillRect.argtypes = [W.HDC, C.POINTER(W.RECT), W.HBRUSH]
        self.gdi.CreateSolidBrush.argtypes = [W.DWORD]
        self.gdi.CreateSolidBrush.restype = W.HBRUSH
        self.gdi.DeleteObject.argtypes = [W.HGDIOBJ]
        self.user.PeekMessageW.argtypes = [C.POINTER(W.MSG), W.HWND, W.UINT, W.UINT, W.UINT]
        self.user.TranslateMessage.argtypes = [C.POINTER(W.MSG)]
        self.user.DispatchMessageW.argtypes = [C.POINTER(W.MSG)]
        self.user.DispatchMessageW.restype = result_type
        self.kernel.GetModuleHandleW.argtypes = [W.LPCWSTR]
        self.kernel.GetModuleHandleW.restype = W.HMODULE

        @wndproc
        def procedure(hwnd, message, wp, lp):
            if message == 0x14:  # WM_ERASEBKGND: our complete FillRect owns all pixels.
                return 1
            return self.user.DefWindowProcW(hwnd, message, wp, lp)

        self.procedure = procedure
        self.instance = self.kernel.GetModuleHandleW(None)
        self.name = "OWCOwnCaptureFixture-" + str(os.getpid())
        definition = WindowClass(0, procedure, 0, 0, self.instance, None, None, None, None, self.name)
        try:
            self.atom = self.user.RegisterClassW(C.byref(definition))
            assert self.atom, C.get_last_error()
            before = self.user.GetForegroundWindow()
            self.hwnd = self.user.CreateWindowExW(0x08000080, self.name, "Disposable capture pattern",
                0x80000000, self.left, self.top, self.width, self.height, None, None, self.instance, None)
            assert self.hwnd, C.get_last_error()
            self.draw()
            assert self.user.GetForegroundWindow() == before, "Pattern window activated itself"
            os.environ["OWC_OWN_CAPTURE_WINDOW"] = str(self.hwnd)
        except BaseException:
            self.close()
            raise

    def draw(self):
        assert self.user.SetWindowPos(self.hwnd, W.HWND(-1), self.left, self.top,
            self.width, self.height, 0x10 | 0x40), C.get_last_error()  # NOACTIVATE | SHOWWINDOW
        grey = 20 + (int(time.monotonic() * 11) % 28) * 7
        brush = self.gdi.CreateSolidBrush(grey | (grey << 8) | (grey << 16))
        dc = self.user.GetDC(self.hwnd)
        try:
            assert brush and dc, C.get_last_error()
            assert self.user.FillRect(dc, C.byref(W.RECT(0, 0, self.width, self.height)), brush)
            assert self.gdi.GdiFlush()
        finally:
            if dc:
                self.user.ReleaseDC(self.hwnd, dc)
            if brush:
                self.gdi.DeleteObject(brush)
        message = W.MSG()
        while self.user.PeekMessageW(C.byref(message), None, 0, 0, 1):
            self.user.TranslateMessage(C.byref(message))
            self.user.DispatchMessageW(C.byref(message))
        for y in range(3):
            for x in range(3):
                point = W.POINT(self.left + 1 + (self.width - 3) * x // 2,
                                self.top + 1 + (self.height - 3) * y // 2)
                assert self.user.WindowFromPoint(point) == self.hwnd, "Own pattern is covered; abort"

    def close(self):
        if self.hwnd:
            self.user.DestroyWindow(self.hwnd)
            self.hwnd = None
        if self.atom:
            self.user.UnregisterClassW(self.name, self.instance)
            self.atom = 0
        if self.old_environment is None:
            os.environ.pop("OWC_OWN_CAPTURE_WINDOW", None)
        else:
            os.environ["OWC_OWN_CAPTURE_WINDOW"] = self.old_environment


class ChildJob:
    """Only our Node/Chrome descendants are killed if a receiver assertion times out."""
    def __init__(self):
        class Basic(C.Structure):
            _fields_ = [("process_time", C.c_int64), ("job_time", C.c_int64), ("flags", W.DWORD),
                        ("min_work", C.c_size_t), ("max_work", C.c_size_t), ("processes", W.DWORD),
                        ("affinity", C.c_size_t), ("priority", W.DWORD), ("scheduling", W.DWORD)]
        class Extended(C.Structure):
            _fields_ = [("basic", Basic), ("io", C.c_uint64 * 6), ("memory", C.c_size_t * 4)]
        self.kernel = C.WinDLL("kernel32", use_last_error=True)
        self.kernel.CreateJobObjectW.argtypes = [W.LPVOID, W.LPCWSTR]
        self.kernel.CreateJobObjectW.restype = W.HANDLE
        self.kernel.SetInformationJobObject.argtypes = [W.HANDLE, C.c_int, W.LPVOID, W.DWORD]
        self.kernel.AssignProcessToJobObject.argtypes = [W.HANDLE, W.HANDLE]
        self.kernel.OpenProcess.argtypes = [W.DWORD, W.BOOL, W.DWORD]
        self.kernel.OpenProcess.restype = W.HANDLE
        self.kernel.CloseHandle.argtypes = [W.HANDLE]
        self.handle = self.kernel.CreateJobObjectW(None, None)
        assert self.handle, C.get_last_error()
        limits = Extended()
        limits.basic.flags = 0x2000  # JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
        if not self.kernel.SetInformationJobObject(self.handle, 9, C.byref(limits), C.sizeof(limits)):
            self.close()
            raise C.WinError(C.get_last_error())

    def assign(self, pid):
        process = self.kernel.OpenProcess(0x101, False, pid)  # SET_QUOTA | TERMINATE
        assert process, C.get_last_error()
        try:
            assert self.kernel.AssignProcessToJobObject(self.handle, process), C.get_last_error()
        finally:
            self.kernel.CloseHandle(process)

    def close(self):
        if self.handle:
            self.kernel.CloseHandle(self.handle)
            self.handle = None


def test_port_owners(port):
    """Failure diagnostics are restricted to this fixture's own public port."""
    class Row(C.Structure):
        _fields_ = [("state", W.DWORD), ("local_address", W.DWORD), ("local_port", W.DWORD),
                    ("remote_address", W.DWORD), ("remote_port", W.DWORD), ("pid", W.DWORD)]
    api = C.WinDLL("iphlpapi")
    api.GetExtendedTcpTable.argtypes = [W.LPVOID, C.POINTER(W.DWORD), W.BOOL, W.ULONG, C.c_int, W.ULONG]
    size = W.DWORD()
    api.GetExtendedTcpTable(None, C.byref(size), False, socket.AF_INET, 5, 0)
    buffer = C.create_string_buffer(size.value)
    if api.GetExtendedTcpTable(buffer, C.byref(size), False, socket.AF_INET, 5, 0) != 0:
        return [{"diagnostic": "TCP table unavailable"}]
    count = C.cast(buffer, C.POINTER(W.DWORD))[0]
    rows = []
    for index in range(count):
        row = Row.from_buffer(buffer, C.sizeof(W.DWORD) + index * C.sizeof(Row))
        if socket.ntohs(row.local_port & 0xffff) == port:
            rows.append({"state": row.state, "pid": row.pid, "fixturePID": os.getpid()})
    return rows


async def run(base, dll_path, args):
    pattern = None
    child = None
    job = None
    dll = None
    port = None
    old_pause_environment = os.environ.get("OWC_PAUSE_PUBLISH_FILE")
    try:
        if args.owned_window:
            pattern = PatternWindow()
        dll = C.WinDLL(str(dll_path))
        dll.Live_GetInfo.argtypes = [W.LPWSTR, W.DWORD]
        dll.Live_GetInfo.restype = W.DWORD
        dll.Live_Start.argtypes = [W.LPCWSTR]
        dll.Live_Start.restype = C.c_int
        dll.Live_Poll.restype = C.c_int

        def info():
            buffer = C.create_unicode_buffer(50000)
            assert dll.Live_GetInfo(buffer, len(buffer)) <= len(buffer)
            return json.loads(buffer.value)

        expected = "fixture-own-window" if pattern else "synthetic"
        assert info()["captureSource"] == expected, "Refuse unrestricted production capture DLL"
        server = base / "server"
        (server / "runtime/live").mkdir(parents=True)
        shutil.copy2(ROOT / "runtime/live/srs.exe", server / "runtime/live/srs.exe")
        shutil.copytree(ROOT / "web", server / "web")
        with socket.socket() as reservation:
            reservation.bind(("127.0.0.1", 0))
            port = reservation.getsockname()[1]
        width, height = (pattern.width, pattern.height) if pattern else (1920, 1032)
        config = {"root": str(server), "session": str(server / "state"),
                  "left": pattern.left if pattern else 0, "top": pattern.top if pattern else 0,
                  "width": width, "height": height, "fps": 15, "quality": 75,
                  "maxViewers": 2, "port": port, "remoteControl": False,
                  "allowPasteFiles": False, "accessKey": "CapturePipelineFixture"}
        pause_file = base / "pause-publisher"
        if args.stall_reader:
            os.environ["OWC_PAUSE_PUBLISH_FILE"] = str(pause_file)
        assert dll.Live_Start(json.dumps(config)) == 1, "Native test host failed to start"
        deadline = time.monotonic() + 35
        while dll.Live_Poll() == 1 and time.monotonic() < deadline:
            if pattern:
                pattern.draw()
            await asyncio.sleep(.03)
        state = info()
        assert state["state"] == 2, state["error"]
        url = next(item for item in state["urls"] if item.startswith("http://127.0.0.1:"))
        job = ChildJob()
        browser_args = [str(ROOT / "tests/live_capture_pipeline_browser.cjs"), url,
                        str(width), str(args.seconds // 5)]
        if args.viewer_canvas:
            browser_args.append("canvas")
        if args.stall_reader:
            browser_args = [str(ROOT / "tests/live_capture_stall_browser.cjs"), url,
                            str(pause_file), args.stall_reader, str(base / "reference-reader.js")]
        child = await asyncio.create_subprocess_exec(str(args.node), *browser_args,
            stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.STDOUT)
        job.assign(child.pid)

        async def read_output():
            while line := await child.stdout.readline():
                print(line.decode("utf-8", errors="replace").rstrip(), flush=True)
            return await child.wait()

        reader = asyncio.create_task(read_output())
        deadline = time.monotonic() + args.seconds + 70
        while not reader.done():
            if pattern:
                pattern.draw()
            assert dll.Live_Poll() == 2, info()["error"]
            assert time.monotonic() < deadline, "Native capture test timed out"
            await asyncio.sleep(.03)
        assert await reader == 0, "Browser media assertions failed"
        print("PASS complete native capture pipeline", flush=True)
    finally:
        if job:
            job.close()
        if child is not None and child.returncode is None:
            child.kill()
            await child.wait()
        try:
            if dll:
                dll.Live_Stop()
                buffer = C.create_unicode_buffer(50000)
                dll.Live_GetInfo(buffer, len(buffer))
                state = json.loads(buffer.value)
                assert state["state"] == 0 and state["processes"] == [], "Owned host failed to stop"
            if port:
                with socket.socket() as check:
                    check.settimeout(.5)
                    connected = check.connect_ex(("127.0.0.1", port)) == 0
                    assert not connected, "Owned listener survived stop: " + repr(test_port_owners(port))
        finally:
            if pattern:
                pattern.close()
            if old_pause_environment is None:
                os.environ.pop("OWC_PAUSE_PUBLISH_FILE", None)
            else:
                os.environ["OWC_PAUSE_PUBLISH_FILE"] = old_pause_environment
        print("PASS cleanup only: own window, child job, native host and listener closed", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--owned-window", action="store_true")
    parser.add_argument("--build-only", action="store_true")
    parser.add_argument("--viewer-canvas", action="store_true",
                        help="Use the actual Canvas viewer page and validate its rendered pixels")
    parser.add_argument("--seconds", type=int, default=60)
    parser.add_argument("--fpc", type=Path, default=Path("D:/lazarus/fpc/3.2.2/bin/x86_64-win64/fpc.exe"))
    parser.add_argument("--node", type=Path, default=ROOT / "lib/analysis-tools/node-v24.23.0-win-x64/node.exe")
    parser.add_argument("--stall-reader", choices=["baseline", "current"],
                        help="Pause only RTMP packets and test the actual viewer's stall handling")
    parser.add_argument("--baseline-ref", default="6b3c523",
                        help="Git revision of reader.js before the media-progress watchdog")
    args = parser.parse_args()
    assert os.name == "nt", "Windows-only native integration test"
    assert args.seconds >= 20 and args.seconds % 5 == 0, "Use >=20 seconds, divisible by 5"
    assert args.fpc.is_file() and args.node.is_file(), "Specify installed FPC and Node"
    assert (ROOT / "runtime/live/srs.exe").is_file(), "Install the SRS component first"
    base = ROOT / "lib/live-capture-pipeline" / ("run-" + str(os.getpid()) + "-" + str(time.time_ns()))
    base.mkdir(parents=True)
    if args.stall_reader:
        assert not args.viewer_canvas, "Choose continuous Canvas or the dedicated sender-gap test"
        assert not args.owned_window, "The stall case deliberately uses only memory-DIB pixels"
        build_fixture.pause_packets = True
        if args.stall_reader == "baseline":
            old_reader = subprocess.run(["git", "show", args.baseline_ref + ":web/reader.js"],
                                        cwd=ROOT, stdout=subprocess.PIPE, check=True).stdout
            assert b"watchMedia" not in old_reader, "Choose the reader before media-progress detection"
            (base / "reference-reader.js").write_bytes(old_reader)
    dll_path = build_fixture(base, args.owned_window, args.fpc)
    print("Built isolated current-source fixture:", base.relative_to(ROOT), flush=True)
    if not args.build_only:
        asyncio.run(run(base, dll_path, args))


if __name__ == "__main__":
    main()
