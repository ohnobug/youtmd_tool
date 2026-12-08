"""Synthetic MF/SRS only: language changes preserve an actual ready stream."""
import ctypes as C
import json
import os
from pathlib import Path
import socket
import time
import uuid

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'lib/native-error-i18n'
LANGUAGES = ('zh-CN', 'zh-TW', 'en', 'ru', 'es', 'ja', 'ar')
checks = 0

def check(value, label):
    global checks
    assert value, label
    checks += 1
    print('PASS', label, flush=True)

def free_port():
    with socket.socket() as sock:
        sock.bind(('127.0.0.1', 0))
        return sock.getsockname()[1]

def main():
    profile = OUT / ('runtime-' + uuid.uuid4().hex)
    profile.mkdir(parents=True)
    previous = os.environ.get('LOCALAPPDATA')
    os.environ['LOCALAPPDATA'] = str(profile)
    dll = None
    try:
        dll = C.WinDLL(str(OUT / 'synthetic-bin/DesktopLive-i18n-synthetic.dll'))
        dll.Live_Start.argtypes = [C.c_wchar_p]
        dll.Live_Start.restype = C.c_int
        dll.Live_Poll.restype = C.c_int
        dll.Live_SetLanguage.argtypes = [C.c_wchar_p]
        dll.Live_GetInfo.argtypes = [C.c_wchar_p, C.c_uint32]
        dll.Live_GetInfo.restype = C.c_uint32

        def info():
            size = dll.Live_GetInfo(None, 0)
            assert 2 <= size <= 100000
            buffer = C.create_unicode_buffer(size)
            dll.Live_GetInfo(buffer, size)
            return json.loads(buffer.value)

        check(info()['captureSource'] == 'synthetic', 'capture source is proven synthetic before Start')
        config = dict(root=str(ROOT), session=str(profile / 'session'), left=0, top=0,
                      width=320, height=180, fps=15, quality=75, port=free_port(),
                      maxViewers=2, remoteControl=False, allowPasteFiles=False,
                      accessKey='synthetic-i18n-' + uuid.uuid4().hex, language='zh-CN')
        check(dll.Live_Start(json.dumps(config, ensure_ascii=False)) == 1,
              'independent synthetic DLL starts its own native MF and SRS session')
        deadline = time.monotonic() + 20
        while time.monotonic() < deadline:
            state = dll.Live_Poll()
            snapshot = info()
            if state == 2:
                break
            assert state >= 0, snapshot.get('error')
            time.sleep(.05)
        else:
            raise AssertionError('synthetic publisher did not become actually ready')
        urls, processes = snapshot['urls'], snapshot['processes']
        check(bool(urls) and len(processes) == 1, 'real readiness has a native publisher and one owned SRS process')
        for language in LANGUAGES:
            dll.Live_SetLanguage(language)
            check(dll.Live_Poll() == 2, 'language change preserves actual ready state ' + language)
            snapshot = info()
            check(snapshot['language'] == language and snapshot['errorLanguage'] == language,
                  'runtime metadata follows the selected language ' + language)
            check(snapshot['urls'] == urls and snapshot['processes'] == processes,
                  'language change does not restart listeners processes or access keys ' + language)
            check(not snapshot['remoteControlAllowed'] and not snapshot['pasteFilesAllowed'],
                  'language change cannot grant remote permissions ' + language)
        dll.Live_Stop()
        snapshot = info()
        check(snapshot['state'] == 0 and snapshot['processes'] == [],
              'explicit Stop cleans up the owned synthetic session after language changes')
        with socket.socket() as probe:
            probe.settimeout(.5)
            check(probe.connect_ex(('127.0.0.1', snapshot['port'])) != 0,
                  'the test HTTP listener is no longer reachable after Stop')
        print('PASS', checks, 'synthetic ready-DLL language lifecycle checks', flush=True)
    finally:
        if dll is not None:
            dll.Live_Stop()
        if previous is None:
            os.environ.pop('LOCALAPPDATA', None)
        else:
            os.environ['LOCALAPPDATA'] = previous

if __name__ == '__main__':
    main()
