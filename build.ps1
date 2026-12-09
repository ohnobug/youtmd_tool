param([string]$LazarusDir = 'D:\lazarus', [switch]$Test, [string]$OutputName='Youtmd', [switch]$SkipLiveDll, [switch]$InteractiveEffects)
$ErrorActionPreference = 'Stop'
if ($OutputName -notmatch '^[\p{L}\p{N}_-]+$') { throw 'Invalid output filename.' }
Push-Location $PSScriptRoot
$originalTestProfile=[Environment]::GetEnvironmentVariable('LOCALAPPDATA','Process')
if($Test){
    $outerTestProfile=Join-Path $PSScriptRoot ('lib\tests\suite-outer-'+[guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force -Path $outerTestProfile | Out-Null
    [Environment]::SetEnvironmentVariable('LOCALAPPDATA',$outerTestProfile,'Process')
}
try {
    $compilerBin = Join-Path $LazarusDir 'fpc\3.2.2\bin\x86_64-win64'
    if (!(Test-Path -LiteralPath 'assets\youtmd.ico')) {
        & (Join-Path $PSScriptRoot 'assets\generate-icon.ps1')
    }
    & (Join-Path $PSScriptRoot 'tools\generate-share-page.ps1')
    New-Item -ItemType Directory -Force -Path 'bin', 'lib', 'lib\tests', 'lib\live-dll', 'lib\test-bin' | Out-Null
    $qrRuntime = Join-Path $PSScriptRoot 'runtime\qr'
    # OCR is optional for core builds. Build its small C++ bridge explicitly
    # with tools/build-native-ocr.ps1; runtime installation never needs Python.
    $qrLibrary = Join-Path $qrRuntime 'QRCodeNative.dll'
    if (!(Test-Path -LiteralPath $qrLibrary -PathType Leaf)) {
        & (Join-Path $PSScriptRoot 'tools\build-qr-decoder.ps1')
        if (!(Test-Path -LiteralPath $qrLibrary -PathType Leaf)) { throw '离线二维码 DLL 构建失败' }
    }
    # Reuse an existing portable component without needing MSVC. Identical
    # files may already be loaded by a test; do not overwrite them needlessly.
    $qrHash = (Get-FileHash -LiteralPath $qrLibrary -Algorithm SHA256).Hash
    $qrTargets = @((Join-Path $PSScriptRoot 'bin\QRCodeNative.dll'))
    if ($Test) { $qrTargets += Join-Path $PSScriptRoot 'lib\test-bin\QRCodeNative.dll' }
    foreach ($qrTarget in $qrTargets) {
        if (!(Test-Path -LiteralPath $qrTarget -PathType Leaf) -or (Get-FileHash -LiteralPath $qrTarget -Algorithm SHA256).Hash -ne $qrHash) {
            Copy-Item -LiteralPath $qrLibrary -Destination $qrTarget -Force
        }
    }
    if (!$SkipLiveDll) {
        & (Join-Path $compilerBin 'fpc.exe') '-Mobjfpc' '-Sh' '-O-' '-O1' '-Fusrc' '-FUlib\live-dll' '-FEbin' 'native\DesktopLive.lpr'
        if ($LASTEXITCODE -ne 0) { throw '直播控制 DLL 编译失败' }
    }
    & (Join-Path $compilerBin 'windres.exe') '--preprocessor' (Join-Path $compilerBin 'cpp.exe') '-i' 'app.rc' '-o' 'app.res' '-O' 'res'
    if ($LASTEXITCODE -ne 0) { throw '资源编译失败' }
    # Keep release units separate from compile-time synthetic capture tests.
    $productionUnits = "lib\production\$OutputName"
    New-Item -ItemType Directory -Force -Path $productionUnits | Out-Null
    # FPC 3.2.2 Win64 -O2 miscompiles live-toolbar width into an uninitialized
    # register. Reset additive optimizer flags before O1 and rebuild all units.
    & (Join-Path $LazarusDir 'lazbuild.exe') "--lazarusdir=$LazarusDir" '--ws=win32' '--build-all' '--build-mode=Release' "--opt=-O- -O1 -FU$productionUnits -obin/$OutputName.exe" 'OffWorkCountdown.lpi'
    if ($LASTEXITCODE -ne 0) { throw '项目编译失败' }
    if ($Test) {
        # Native error localization checks load a separate DLL RTL beside the
        # test executable; use the DLL from this same production build.
        if (Test-Path -LiteralPath 'bin\DesktopLive.dll') {
            Copy-Item -LiteralPath 'bin\DesktopLive.dll' -Destination 'lib\test-bin\DesktopLive.dll' -Force
        }
        & (Join-Path $compilerBin 'fpc.exe') '-Mobjfpc' '-Sh' '-Fusrc' '-FUlib\tests' '-FElib\test-bin' 'tests\clock_tests.lpr'
        if ($LASTEXITCODE -ne 0) { throw '测试编译失败' }
        & '.\lib\test-bin\clock_tests.exe'
        if ($LASTEXITCODE -ne 0) { throw '测试失败' }
        & (Join-Path $compilerBin 'fpc.exe') '-Mobjfpc' '-Sh' '-Fusrc' '-FUlib\tests' '-FElib\test-bin' 'tests\income_tests.lpr'
        if ($LASTEXITCODE -ne 0) { throw '收入测试编译失败' }
        & '.\lib\test-bin\income_tests.exe'
        if ($LASTEXITCODE -ne 0) { throw '收入与工作制测试失败' }
        & (Join-Path $compilerBin 'fpc.exe') '-Mobjfpc' '-Sh' '-Fusrc' '-FUlib\tests' '-FElib\test-bin' 'tests\popup_tests.lpr'
        if ($LASTEXITCODE -ne 0) { throw '浮动面板测试编译失败' }
        & '.\lib\test-bin\popup_tests.exe'
        if ($LASTEXITCODE -ne 0) { throw '浮动面板边界检查失败' }
        & (Join-Path $compilerBin 'fpc.exe') '-Mobjfpc' '-Sh' '-Fusrc' '-FUlib\tests' '-FElib\test-bin' 'tests\tools_tests.lpr'
        if ($LASTEXITCODE -ne 0) { throw '工具配置测试编译失败' }
        & '.\lib\test-bin\tools_tests.exe'
        if ($LASTEXITCODE -ne 0) { throw '工具配置和热键检查失败' }
        & (Join-Path $compilerBin 'fpc.exe') '-Mobjfpc' '-Sh' '-Fusrc' '-FUlib\tests' '-FElib\test-bin' 'tests\composition_tests.lpr'
        if ($LASTEXITCODE -ne 0) { throw '渲染测试编译失败' }
        & '.\lib\test-bin\composition_tests.exe'
        if ($LASTEXITCODE -ne 0) { throw 'DirectComposition 渲染测试失败' }
        $lclFlags = @('-Mobjfpc','-Scghi','-O-','-O1','-Fusrc',"-Fu$LazarusDir\lcl\units\x86_64-win64", "-Fu$LazarusDir\lcl\units\x86_64-win64\win32", "-Fu$LazarusDir\components\lazutils\lib\x86_64-win64",'-FUlib\tests','-FElib\test-bin')
        $nativeTests = @('imageeditor_tests','selector_tests','capture_pin_flow_tests','capture_edit_overlay_tests','tools_ui_tests','workspace_tests','workspace_hotkey_tests','global_hotkey_dropdown_tests','workspace_refresh_tests','media_actions_tests','media_shell_tests','page_prewarm_tests','native_settings_controls_tests','settings_wheel_tests','native_h264_tests','nativertmp_tests','recording_frame_v5_tests','recording_frame_move_tests','live_workflow_tests','widget_drag_tests','clock_design_tests','clock_layout_tests','clock_resize_tests','clock_context_tests','cursor_isolation_tests','cursor_sidebar_tests','v16_probe','v16_settings_tests','v16_checkbox_tests','v16_scrollbox_tests','configstore_tests','config_adapter_tests','media_library_config_tests','hotkey_registration_tests','share_state_tests','nativechat_tests','share_upload_ui_tests','share_qr_tests','share_page_tests','startup_tests','action_shortcuts_tests','editor_shortcuts_ui_tests','image_toolbar_tests','tray_icon_tests')
        $nativeTests += @('qrdecoder_tests','window_capture_target_tests','capture_roi_tests','capture_drag_preview_tests','annotation_cursor_tests','capture_mask_redraw_tests','capture_history_tests','screenshot_qr_ui_tests','ocr_window_tests','media_confirm_dialog_tests','profile_state_restart_tests','recording_default_region_tests','live_copy_tests')
        $nativeTests += @('workspace_restore_paint_tests','clock_toolbar_tests','widget_transparency_tests','language_tests','language_ui_tests')
        $nativeTests += @('v16_native_scrollbar_tests')
        $nativeTests += @('native_ocr_tests','inline_ocr_tests','inline_ocr_worker_tests','remote_control_tests','native_clipboard_text_tests','live_address_tests','live_toolbar_tests','recording_toolbar_capture_tests','region_language_tests','live_language_tests')
        $nativeTests += @('live_layout_register_tests','empty_capture_tests','empty_edit_tests','live_hotkey_lifecycle_tests')
        $nativeTests += @('live_frame_visibility_tests','drawing_visibility_tests','capture_session_input_tests')
        $nativeTests += @('live_preview_tests','live_qr_ui_tests')
        $nativeTests += @('fps_settings_tests','service_links_tests','remote_files_tests','native_error_i18n_tests','native_error_dialog_tests')
        $nativeTests += @('video_gif_config_tests','video_gif_tests','video_gif_dialog_tests','video_gif_i18n_tests','pin_resize_selection_tests')
        $nativeTests += @('capture_surface_tests')
        $nativeTests += @('live_key_interaction_tests','recording_workspace_visibility_tests','desktop_copy_feedback_tests','copy_feedback_tests')
        $nativeTests += @('pin_window_isolation_tests')
        $nativeTests += @('live_frozen_drawing_tests','screenshot_color_picker_tests','selector_performance_tests')
        $nativeTests += @('recording_audio_tests')
        $nativeTests += @('capture_resize_commit_tests','selector_native_drag_tests')
        if ($InteractiveEffects) {
            # These legacy integration checks deliberately capture the desktop,
            # replace system cursors, or attach widgets to Explorer.
            $nativeTests += @('native_recorder_tests','cursor_tests','widget_tests','alpha_widget_tests')
        }
        foreach ($nativeTest in $nativeTests) {
            & (Join-Path $compilerBin 'fpc.exe') @lclFlags "tests\$nativeTest.lpr"
            if ($LASTEXITCODE -ne 0) { throw "$nativeTest 编译失败" }
            & ".\lib\test-bin\$nativeTest.exe"
            if ($LASTEXITCODE -ne 0) { throw "$nativeTest 验证失败" }
        }
        # Test instrumentation must never reuse or poison production units.
        $iconUnits = 'lib\tests\v16-icon-assets-units'
        New-Item -ItemType Directory -Force -Path $iconUnits | Out-Null
        $iconFlags = @($lclFlags | Where-Object { $_ -cnotmatch '^-FU' }) + @("-FU$iconUnits")
        & (Join-Path $compilerBin 'fpc.exe') '-B' '-dV16_ICON_ASSET_TESTS' @iconFlags 'tests\v16_icon_assets_tests.lpr'
        if ($LASTEXITCODE -ne 0) { throw 'v16_icon_assets_tests 编译失败' }
        & '.\lib\test-bin\v16_icon_assets_tests.exe'
        if ($LASTEXITCODE -ne 0) { throw 'v16_icon_assets_tests 验证失败' }
        foreach ($dpi in @(144,192)) {
            & '.\lib\test-bin\v16_probe.exe' $dpi
            if ($LASTEXITCODE -ne 0) { throw "V16 DPI $dpi 验证失败" }
        }
        $syntheticUnits = 'lib\tests\synthetic-recorder-units'
        New-Item -ItemType Directory -Force -Path $syntheticUnits | Out-Null
        & (Join-Path $compilerBin 'fpc.exe') '-B' '-dOWC_SYNTHETIC_CAPTURE' '-Mobjfpc' '-Sh' '-Fusrc' "-FU$syntheticUnits" '-FElib\test-bin' 'tests\recording_origin_tests.lpr'
        if ($LASTEXITCODE -ne 0) { throw 'recording_origin_tests 编译失败' }
        & '.\lib\test-bin\recording_origin_tests.exe'
        if ($LASTEXITCODE -ne 0) { throw 'recording_origin_tests 验证失败' }
        $audioUnits = 'lib\tests\synthetic-recording-audio-units'
        New-Item -ItemType Directory -Force -Path $audioUnits | Out-Null
        & (Join-Path $compilerBin 'fpc.exe') '-B' '-dOWC_SYNTHETIC_CAPTURE' '-dOWC_SYNTHETIC_AUDIO' '-Mobjfpc' '-Scghi' '-O-' '-O1' '-Fusrc' "-FU$audioUnits" '-FElib\test-bin' 'tests\recording_audio_worker_tests.lpr'
        if ($LASTEXITCODE -ne 0) { throw 'recording_audio_worker_tests 编译失败' }
        & '.\lib\test-bin\recording_audio_worker_tests.exe'
        if ($LASTEXITCODE -ne 0) { throw 'recording_audio_worker_tests 验证失败' }
        $fpsUnits = 'lib\tests\synthetic-high-fps-units'
        New-Item -ItemType Directory -Force -Path $fpsUnits | Out-Null
        & (Join-Path $compilerBin 'fpc.exe') '-B' '-dOWC_SYNTHETIC_CAPTURE' '-Mobjfpc' '-Scghi' '-O-' '-O1' '-Fusrc' "-FU$fpsUnits" '-FElib\test-bin' 'tests\high_fps_tests.lpr'
        if ($LASTEXITCODE -ne 0) { throw 'high_fps_tests 编译失败' }
        & '.\lib\test-bin\high_fps_tests.exe'
        if ($LASTEXITCODE -ne 0) { throw 'high_fps_tests 验证失败' }
        $shareFixture = 'lib\share-default-fixture\' + [guid]::NewGuid().ToString('N')
        New-Item -ItemType Directory -Force -Path $shareFixture | Out-Null
        & (Join-Path $compilerBin 'fpc.exe') '-B' '-Mobjfpc' '-Scghi' '-O-' '-O1' '-Fusrc' "-FU$shareFixture" "-FE$shareFixture" 'tests\share_default_directory_tests.lpr'
        if ($LASTEXITCODE -ne 0) { throw 'share_default_directory_tests 编译失败' }
        & (Join-Path $shareFixture 'share_default_directory_tests.exe')
        if ($LASTEXITCODE -ne 0) { throw 'share_default_directory_tests 验证失败' }
    }
    Write-Output (Join-Path $PSScriptRoot ("bin\$OutputName.exe"))
} finally {
    if($Test){[Environment]::SetEnvironmentVariable('LOCALAPPDATA',$originalTestProfile,'Process')}
    Pop-Location
}
