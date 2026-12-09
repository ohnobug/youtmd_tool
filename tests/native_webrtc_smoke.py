"""Real SRS/WHEP browser fan-out using the compile-time synthetic MF source.

OWC_TEST_DLL may be an absolute test-DLL path. Production DLLs are rejected
before Live_Start, so this test never captures the user's desktop. The default
receiver is real Chrome. OWC_TEST_RECEIVER=aiortc selects an optional interop
diagnostic; it retains strict media assertions and is not a browser substitute.
"""
import asyncio
import ctypes
import http.client
import json
import os
from pathlib import Path
import re
import shutil
import socket
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
WIDTH = int(os.environ.get("OWC_TEST_WIDTH", "320"))
HEIGHT = int(os.environ.get("OWC_TEST_HEIGHT", "180"))
KEEPALIVE_LOOPS = int(os.environ.get("OWC_TEST_KEEPALIVE_LOOPS", "200"))
sys.path.insert(0, str(ROOT / "lib" / "webrtc-testdeps"))
if os.environ.get("OWC_TEST_RECEIVER", "browser") == "aiortc":
    from aiortc import RTCPeerConnection, RTCConfiguration, RTCSessionDescription

DLL_PATH = Path(os.environ.get("OWC_TEST_DLL", "DesktopLiveSynthetic.dll"))
if not DLL_PATH.is_absolute():
    DLL_PATH = ROOT / "bin" / DLL_PATH
dll = ctypes.WinDLL(str(DLL_PATH))
dll.Live_Start.argtypes = [ctypes.c_wchar_p]
dll.Live_Start.restype = ctypes.c_int
dll.Live_GetInfo.argtypes = [ctypes.c_wchar_p, ctypes.c_uint32]
dll.Live_GetInfo.restype = ctypes.c_uint32
dll.Live_Poll.restype = ctypes.c_int
dll.Live_Stop.restype = None


def info():
    buffer = ctypes.create_unicode_buffer(24000)
    size = dll.Live_GetInfo(buffer, len(buffer))
    assert size <= len(buffer)
    return json.loads(buffer.value)


def endpoint(page_url):
    page = urllib.parse.urlsplit(page_url)
    assert re.fullmatch(r"/(?:[A-Za-z0-9._~-]{1,64}/)?", page.path), page.path
    token = page.path.strip("/")
    return urllib.parse.urlunsplit((page.scheme, page.netloc, page.path + "whep",
                                    urllib.parse.urlencode({"app": "live", "stream": token}), ""))


def session_location(url, value):
    assert value, "WHEP response is missing a public session lease"
    resource = urllib.parse.urlsplit(urllib.parse.urljoin(url, value))
    origin = urllib.parse.urlsplit(url)
    prefix = origin.path[:-len("whep")]
    assert (resource.scheme, resource.netloc) == (origin.scheme, origin.netloc), value
    assert not resource.query and not resource.fragment, value
    assert re.fullmatch(re.escape(prefix) + r"session/[a-f0-9]{32}", resource.path, re.I), value
    return resource.geturl()


def post_offer(url, body):
    request = urllib.request.Request(url, data=body.encode(), method="POST",
                                     headers={"Content-Type": "application/sdp", "Accept": "application/sdp"})
    with urllib.request.urlopen(request, timeout=12) as response:
        assert response.status == 201, response.status
        assert response.headers.get_content_type() == "application/sdp", response.headers
        resource = session_location(url, response.headers.get("Location"))
        answer = response.read().decode()
        assert answer.startswith("v=0\r\n") and "m=video" in answer, answer[:80]
        return answer, resource


def delete_session(url):
    request = urllib.request.Request(url, method="DELETE")
    with urllib.request.urlopen(request, timeout=4) as response:
        assert response.status in (200, 204), response.status
        response.read()


class Receiver:
    def __init__(self):
        self.pc = RTCPeerConnection(RTCConfiguration(iceServers=[]))
        self.resource = None
        self.frames = 0
        self.means = []
        self.tasks = []
        self.closed = False
        self.received = asyncio.Event()

        @self.pc.on("track")
        def on_track(track):
            assert track.kind == "video", "Desktop streaming must not request audio"

            async def consume():
                while not self.closed:
                    frame = await track.recv()
                    assert frame.width == (WIDTH + 1) // 2 * 2 and frame.height == (HEIGHT + 1) // 2 * 2
                    self.frames += 1
                    if len(self.means) < 8:
                        rgb = frame.to_ndarray(format="rgb24")
                        patch = rgb[4:min(20, HEIGHT), 4:min(20, WIDTH)]
                        assert abs(float(patch[:, :, 0].mean()) - float(patch[:, :, 1].mean())) < 4
                        self.means.append(float(patch.mean()))
                    if len(self.means) >= 8:
                        self.received.set()
            self.tasks.append(asyncio.create_task(consume()))

    async def open(self, url, reject=False):
        self.pc.addTransceiver("video", direction="recvonly")
        await self.pc.setLocalDescription(await self.pc.createOffer())
        assert self.pc.iceGatheringState == "complete"
        try:
            answer, self.resource = await asyncio.to_thread(post_offer, url, self.pc.localDescription.sdp)
        except urllib.error.HTTPError as error:
            if reject:
                assert error.code in (401, 403, 429, 503), error.code
                await self.close()
                return
            raise
        assert not reject, "Viewer limit was not enforced"
        if os.environ.get("OWC_TEST_SAVE_SDP") == "1":
            diagnostic = ROOT / "lib" / "srs-host"
            diagnostic.mkdir(exist_ok=True)
            (diagnostic / ("offer-" + str(id(self)) + ".sdp")).write_text(self.pc.localDescription.sdp)
            (diagnostic / ("answer-" + str(id(self)) + ".sdp")).write_text(answer)
        await self.pc.setRemoteDescription(RTCSessionDescription(answer, "answer"))
        waiter = asyncio.create_task(self.received.wait())
        done, _ = await asyncio.wait([waiter, *self.tasks], timeout=18, return_when=asyncio.FIRST_COMPLETED)
        if waiter not in done:
            waiter.cancel()
            for task in self.tasks:
                if task.done():
                    task.result()  # Preserve decoder/assertion errors instead of hiding them behind a timeout.
            stats = await self.pc.getStats()
            inbound = [vars(item) for item in stats.values() if item.type in ("inbound-rtp", "transport")]
            raise AssertionError({"connection": self.pc.connectionState, "ice": self.pc.iceConnectionState,
                                  "frames": self.frames, "pixelMeans": self.means, "inbound": inbound})
        # The compile-time fixture changes its NV12 Y plane every frame. A
        # decoded static image or a fake ready state cannot satisfy this test.
        assert max(self.means) - min(self.means) > 2.0, self.means

    async def close(self):
        if self.closed:
            return
        self.closed = True
        try:
            if self.resource:
                await asyncio.to_thread(delete_session, self.resource)
                self.resource = None
        finally:
            await self.pc.close()
            for task in self.tasks:
                task.cancel()
            await asyncio.gather(*self.tasks, return_exceptions=True)


async def wait_viewers(count):
    deadline = time.monotonic() + 6
    while time.monotonic() < deadline:
        assert dll.Live_Poll() == 2, info()
        if info()["viewers"] == count:
            return
        await asyncio.sleep(.1)
    assert info()["viewers"] == count, info()


async def verify_browser_fanout(page_url):
    node = Path(os.environ.get("OWC_TEST_NODE", ROOT / "lib" / "analysis-tools" / "node-v24.23.0-win-x64" / "node.exe"))
    browser = await asyncio.create_subprocess_exec(str(node), str(ROOT / "tests" / "srs_browser_fanout.cjs"), page_url,
                                                 stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.STDOUT)
    holding = False
    async def read_results():
        nonlocal holding
        while line := await browser.stdout.readline():
            text = line.decode(errors="replace").rstrip()
            print(text, flush=True)
            if text == "PHASE hold-two-start":
                holding = True
            elif text == "PHASE hold-two-finish":
                holding = False
            phases = {"PHASE two-viewers-ready": 2, "PHASE one-viewer-left": 1,
                      "PHASE replacement-ready": 2, "PHASE all-viewers-closed": 0}
            if text in phases:
                await wait_viewers(phases[text])
        return await browser.wait()
    async def monitor():
        reader = asyncio.create_task(read_results())
        try:
            while not reader.done():
                if holding:
                    assert info()["viewers"] == 2, info()
                await asyncio.sleep(.05)
            return await reader
        finally:
            if not reader.done():
                reader.cancel()
                await asyncio.gather(reader, return_exceptions=True)
    try:
        result = await asyncio.wait_for(monitor(), 100 + KEEPALIVE_LOOPS * .1)
        assert result == 0, "Actual browser SRS media decoding/fan-out failed"
        await wait_viewers(0)
        print("PASS: native viewer counts match browser joins, pagehide release and replacement", flush=True)
    finally:
        if browser.returncode is None:
            browser.kill()
            await browser.wait()


async def verify_aiortc(page_url, peers):
    first, second = Receiver(), Receiver()
    peers += [first, second]
    await asyncio.gather(first.open(endpoint(page_url)), second.open(endpoint(page_url)))
    print("PASS: two concurrent aiortc WHEP receivers decoded eight changing H264 frames each", flush=True)
    await wait_viewers(2)
    for _ in range(KEEPALIVE_LOOPS):
        await asyncio.sleep(.1)
        assert dll.Live_Poll() == 2, info()
    rejected = Receiver()
    peers.append(rejected)
    await rejected.open(endpoint(page_url), reject=True)
    await first.close()
    await wait_viewers(1)
    replacement = Receiver()
    peers.append(replacement)
    await replacement.open(endpoint(page_url))
    await wait_viewers(2)
    print("PASS: aiortc limit, WHEP DELETE and replacement receiver", flush=True)


async def main():
    # This check deliberately precedes Live_Start.
    assert info().get("captureSource") == "synthetic", "Use an OWC_SYNTHETIC_CAPTURE test DLL; desktop capture is forbidden in this test"
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        port = sock.getsockname()[1]
    suffix = "便携直播测试📁" if os.environ.get("OWC_TEST_UNICODE") == "1" else "native-live-srs"
    native_root = ROOT / "lib" / "tests" / (suffix + "-" + str(time.time_ns()))
    (native_root / "runtime" / "live").mkdir(parents=True)
    component_root = Path(os.environ.get("OWC_TEST_PACKAGE_ROOT", ROOT))
    for name in ("srs.exe",):
        shutil.copy2(component_root / "runtime" / "live" / name, native_root / "runtime" / "live" / name)
    shutil.copytree(component_root / "web", native_root / "web")
    assert not (native_root / "runtime" / "ffmpeg.exe").exists()
    assert not (native_root / "runtime" / "live" / "mediamtx.exe").exists()
    config = {"root": str(native_root), "session": str(native_root / "会话目录" / ("直播会话-" + str(time.time_ns()))),
              "left": 10, "top": 10, "width": WIDTH, "height": HEIGHT,
              "fps": 8, "quality": 75, "port": port, "maxViewers": 2,
              "accessKey": os.environ.get("OWC_TEST_PUBLIC_KEY", "")}
    peers, process_handles = [], []
    poll_task = None
    kernel = ctypes.WinDLL("kernel32")
    kernel.OpenProcess.argtypes = [ctypes.c_ulong, ctypes.c_int, ctypes.c_ulong]
    kernel.OpenProcess.restype = ctypes.c_void_p
    kernel.WaitForSingleObject.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
    kernel.CloseHandle.argtypes = [ctypes.c_void_p]
    try:
        assert dll.Live_Start(json.dumps(config)) == 1, info()
        deadline = time.monotonic() + 35
        while dll.Live_Poll() == 1 and time.monotonic() < deadline:
            await asyncio.sleep(.05)
        state = info()
        assert state["state"] == 2 and state["captureSource"] == "synthetic", state
        assert len(state["processes"]) == 1 and state["encoder"] == "Windows Media Foundation" and state["httpServer"] == "Free Pascal native", state
        process_handles = [kernel.OpenProcess(0x100000, False, pid) for pid in state["processes"]]
        assert all(process_handles)
        async def poll_host():
            # Match the application's timer: drain owned process logs and
            # reconcile connection state while receivers negotiate media.
            while True:
                assert dll.Live_Poll() == 2, info()
                await asyncio.sleep(.05)
        poll_task = asyncio.create_task(poll_host())
        print("PASS: DLL started SRS/native HTTP and synthetic Windows MF H264 without FFmpeg/MediaMTX", flush=True)
        page_url = next(url for url in state["urls"] if "127.0.0.1" in url)
        expected_path = "/" + config["accessKey"] + "/" if config["accessKey"] else "/"
        assert urllib.parse.urlsplit(page_url).path == expected_path, page_url
        with urllib.request.urlopen(page_url, timeout=3) as response:
            assert response.headers.get("Content-Type", "").startswith("text/html"), response.headers
            page = response.read()
            assert b"DesktopWHEPReader" in page and b"MediaMTX" not in page
        with urllib.request.urlopen(page_url + "reader.js", timeout=3) as response:
            script = response.read()
            assert b"class DesktopWHEPReader" in script and b"MediaMTX" not in script
        print("PASS: same-origin WHEP page and receiver are served by native Free Pascal HTTP", flush=True)
        for invalid in ("invalid-token/", "api/v1/clients", "rtc/v1/whep/?app=live&stream=wrong"):
            try:
                urllib.request.urlopen(f"http://127.0.0.1:{port}/" + invalid, timeout=3)
                raise AssertionError("Unknown token/API path exposed: " + invalid)
            except urllib.error.HTTPError as error:
                assert error.code in (403, 404), (invalid, error.code)
        print("PASS: unknown viewing paths and private media-server APIs are not public", flush=True)
        token_path = urllib.parse.urlsplit(page_url).path
        for attack in ("../../srs.conf", "..\\..\\srs.conf", "%2e%2e%5c%2e%2e%5csrs.conf", "index.html::$DATA"):
            connection = http.client.HTTPConnection("127.0.0.1", port, timeout=3)
            connection.request("GET", token_path + attack)
            attack_response = connection.getresponse()
            attack_response.read()
            assert attack_response.status in (400, 403, 404), (attack, attack_response.status)
            connection.close()
        print("PASS: static-file whitelist blocks traversal and NTFS stream paths", flush=True)
        if os.environ.get("OWC_TEST_RECEIVER", "browser") == "aiortc":
            await verify_aiortc(page_url, peers)
        else:
            await verify_browser_fanout(page_url)
    except Exception:
        print("DIAGNOSTIC host:", info(), flush=True)
        raise
    finally:
        await asyncio.gather(*(peer.close() for peer in peers), return_exceptions=True)
        if poll_task:
            poll_task.cancel()
            await asyncio.gather(poll_task, return_exceptions=True)
        dll.Live_Stop()
        for handle in process_handles:
            try:
                assert kernel.WaitForSingleObject(handle, 3000) == 0, "Background process remained alive"
            finally:
                kernel.CloseHandle(handle)
    assert info()["state"] == 0 and info()["processes"] == []
    with socket.socket() as sock:
        sock.settimeout(.5)
        assert sock.connect_ex(("127.0.0.1", port)) != 0
    print("PASS: DLL stop closes public listener and both owned child processes", flush=True)


if __name__ == "__main__":
    asyncio.run(main())
