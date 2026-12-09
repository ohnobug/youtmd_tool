# Live access-key input focus regression

## Finding

The access-key edit was enabled and writable. Its input-frame, status-card,
scroll-body, tab, notebook and workspace HWNDs were all enabled; its native
style did not contain `ES_READONLY`. The edit was inside every ancestor's
visible viewport, and a recursive native child-window hit-test reached the
edit itself.

The failure occurred after a successful click: the recording branch of
`TRegionPicker.UpdateSession` called `FHeader.Show` on each status poll. LCL
`Show` performs native show/front activation even when that form is already
visible. This took keyboard focus away from the settings edit. It also
explains the recording-toolbar workspace-hide regression.

The fix is in the recording picker visibility code: status updates must use
nonactivating show/restore only when a required surface is actually missing.
The settings edit did not require a forced Enabled/ReadOnly change. Its empty
access-key semantics remain unchanged.

## Deterministic native reproduction

`tests/live_key_interaction_tests.lpr` launches a child on a newly created,
private Windows desktop using `CreateProcessW` and `STARTUPINFO.lpDesktop`.
The child verifies that this is not the input desktop. It never calls
`SwitchDesktop` or `SendInput`; all top-level fixture windows also remain at
offscreen coordinates. No user window, clipboard or desktop pixels are used.
The profile is an isolated `lib/live-key-interaction/profile-*` directory,
and desktop services use the isolated widget host with system cursor changes
disabled.

The test checks the full HWND enabled/style/viewport/hit-test chain before
clicking its own native edit. It then requires actual `GetFocus=Key.Handle`
before checking recording updates, text entry and deletion. Thus a successful
`WM_CHAR` sent to a disabled or unfocused edit cannot satisfy the test.

FPC 3.2.2 exposes `TProcess.Desktop` without applying it in its Windows launch
implementation. The test uses explicit Unicode `CreateProcessW` instead and
fails closed if desktop isolation is absent.

- Before: a copied source snapshot with the old `RegionPicker` from Git;
  `GetFocus` is the key edit immediately after the native click, then the
  **first** recording status update loses focus and fails the invariant.
  Evidence: `lib/live-key-interaction/before-build.log` and `before-run.log`.
- After: the corrected picker passes **95 checks**, including 96/144/192 DPI,
  twelve consecutive recording/live status refreshes per DPI, native enabled
  and hit-test checks, real thread focus, typing and deletion of the final
  character while preserving the password-free setting.
  Evidence: `lib/live-key-interaction/green-run.log`.

Build flags are `-B -Scghi -O- -O1 -gl -Mobjfpc -Sh`, with independent output
directories under `lib/live-key-interaction`. The test closes its own child,
desktop and native resources, and stops isolated services before restoring
`LOCALAPPDATA`.

## Copy-command integration review

`TDesktopTools.ReportCopy` is the presentation boundary for explicit live URL,
legacy OCR text, direct-selector image and region image copy commands. It is
virtual for isolated tests and suppresses real popup presentation when
`InteractiveSessionWindows=False`.

Direct-selector copying now writes the clipboard before committing history.
A failed write reports failure and leaves history unchanged. A pin editor's
copy handler receives write errors by rethrow; the pin owns its one success or
failure notification, so the controller cannot display a duplicate toast or
commit history after a failed write.

`tests/desktop_copy_feedback_tests.lpr` uses fake image/text writers, a
synthetic capture seam and a feedback sink. It compiles independently; the
root agent runs it in the shared serial GUI validation slot. It does not read
or write the user's clipboard or capture the desktop.
