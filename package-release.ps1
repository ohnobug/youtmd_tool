param([string]$Version = '1.1.4-dev.2', [string]$LazarusDir = 'D:\lazarus', [switch]$SkipBuild, [string]$BinaryPath='bin\Youtmd.exe', [switch]$Lite, [switch]$FullRuntime, [switch]$NoOCR,[switch]$UPX)
$ErrorActionPreference = 'Stop'
if ($Lite -and $FullRuntime) { throw 'Choose Lite or FullRuntime, not both.' }
if ($NoOCR -and $FullRuntime) { throw 'Choose NoOCR or FullRuntime, not both.' }
if ($Lite -and $NoOCR) { throw 'Lite and NoOCR both exclude OCR; choose one switch.' }
$Lite = !$FullRuntime -and !$NoOCR
if ($Version -notmatch '^\d+\.\d+\.\d+([-.][0-9A-Za-z.-]+)?$') { throw 'Invalid release version.' }
Push-Location $PSScriptRoot
try {
    if (!$SkipBuild) { .\build.ps1 -LazarusDir $LazarusDir -Test }
    $releaseExecutable = Join-Path $PSScriptRoot $BinaryPath
    $executableVersion = [System.Diagnostics.FileVersionInfo]::GetVersionInfo($releaseExecutable).FileVersion
    if ($executableVersion -ne ($Version -split '[-+]',2)[0]) { throw "EXE version $executableVersion does not match release $Version." }
    $checksumEncoding = [System.Text.UTF8Encoding]::new($false)
    $qrRuntime = Join-Path $PSScriptRoot 'runtime\qr'
    $qrFiles = @('QRCodeNative.dll','quirc-LICENSE.txt','quirc-build.json')
    foreach ($qrFile in $qrFiles) {
        if (!(Test-Path -LiteralPath (Join-Path $qrRuntime $qrFile) -PathType Leaf)) { throw "离线二维码组件缺失：$qrFile，请先运行 tools\build-qr-decoder.ps1" }
    }
    $projectName = 'Youtmd'
    $releaseDir = Join-Path $PSScriptRoot ('dist\v' + $Version)
    $stageDir = Join-Path $releaseDir ('package-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force -Path $stageDir | Out-Null
    $binaryName = $projectName + '.exe'
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot $BinaryPath) -Destination (Join-Path $stageDir $binaryName)
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'bin\DesktopLive.dll') -Destination $stageDir
    foreach ($docName in @('README.md', 'README.en.md', 'RELEASE_NOTES.md', 'LICENSE', 'THIRD_PARTY_NOTICES.md', 'Install-Components.cmd', 'Start-Here.html')) {
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot $docName) -Destination $stageDir
    }
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'docs') -Destination $stageDir -Recurse
    $developmentTools=@('generate-v16-cursors.cjs','finalize-v16-emoji.py','finalize-v16-hotspots.py','generate-v16-ui-icons.cjs','generate-share-page.ps1','render-v16-reference.ps1','render-clock-reference.ps1','compare-v16-design.py','render-v16-guide.py')
    $developmentTools += @('build-qr-decoder.ps1','build-native-ocr.ps1','build-lighttpd.ps1','package-live-runtime.ps1','package-int8-models.ps1','pack-stage.ps1','*.py','*.cjs','requirements-ocr.txt')
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'tools') -Destination $stageDir -Recurse -Exclude $developmentTools
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'web') -Destination $stageDir -Recurse
    New-Item -ItemType Directory -Path (Join-Path $stageDir 'components') -Force | Out-Null
    if(!$Lite -and !$NoOCR){Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'components\ocr-int8-models.zip') -Destination (Join-Path $stageDir 'components')}
    $ocrEngine=Join-Path $PSScriptRoot 'components\ocr-native-engine-windows-x64.zip'
    if(!(Test-Path -LiteralPath $ocrEngine)){throw 'Native OCR engine package missing; run tools\build-native-ocr.ps1'}
    Copy-Item -LiteralPath $ocrEngine -Destination (Join-Path $stageDir 'components')
    $assetDir = Join-Path $stageDir 'assets'
    New-Item -ItemType Directory -Path $assetDir -Force | Out-Null
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'assets\cursors') -Destination $assetDir -Recurse
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'assets\ui') -Destination $assetDir -Recurse
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'assets\brand') -Destination $assetDir -Recurse
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'assets\youtmd.png') -Destination $assetDir
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'assets\youtmd.ico') -Destination $assetDir
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'assets\clocks.json') -Destination $assetDir
    # Offline QR recognition belongs to every flavor, including Lite and NoOCR.
    $qrDestination = Join-Path $stageDir 'runtime\qr'
    New-Item -ItemType Directory -Path $qrDestination -Force | Out-Null
    foreach ($qrFile in $qrFiles) { Copy-Item -LiteralPath (Join-Path $qrRuntime $qrFile) -Destination $qrDestination }
    # Every flavor must support desktop streaming offline. Lite excludes the
    # installed OCR runtime and weights, not the SRS transport component.
    $runtimeDestination = Join-Path $stageDir 'runtime'
    New-Item -ItemType Directory -Path $runtimeDestination -Force | Out-Null
    $liveDestination = Join-Path $stageDir 'runtime\live'
    New-Item -ItemType Directory -Path $liveDestination -Force | Out-Null
    foreach ($liveFile in @('srs.exe','SRS-LICENSE.txt')) {
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot ('runtime\live\' + $liveFile)) -Destination $liveDestination
    }
    if ($FullRuntime) {
        $nativeOCR=Join-Path $PSScriptRoot 'runtime\ocr'
        if(!(Test-Path -LiteralPath (Join-Path $nativeOCR 'ocr-build.json'))){throw 'Native OCR runtime missing; run tools\build-native-ocr.ps1'}
        Copy-Item -LiteralPath $nativeOCR -Destination (Join-Path $stageDir 'runtime\ocr') -Recurse
    }
    if(Test-Path -LiteralPath (Join-Path $stageDir 'runtime\python')){throw 'Python must not be distributed'}
    Set-Content -LiteralPath (Join-Path $stageDir 'portable.ini') -Value '[Portable]' -Encoding ascii
    if($UPX){& (Join-Path $PSScriptRoot 'tools/pack-stage.ps1') -Directory $stageDir | Out-Null}
    $exeHash = (Get-FileHash -LiteralPath (Join-Path $stageDir $binaryName) -Algorithm SHA256).Hash.ToLowerInvariant()
    $dllHash = (Get-FileHash -LiteralPath (Join-Path $stageDir 'DesktopLive.dll') -Algorithm SHA256).Hash.ToLowerInvariant()
    $qrDllHash = (Get-FileHash -LiteralPath (Join-Path $qrDestination 'QRCodeNative.dll') -Algorithm SHA256).Hash.ToLowerInvariant()
    [System.IO.File]::WriteAllLines((Join-Path $stageDir 'SHA256SUMS.txt'), [string[]]@(
        ($exeHash + '  ' + $binaryName), ($dllHash + '  DesktopLive.dll'), ($qrDllHash + '  runtime/qr/QRCodeNative.dll')
    ), $checksumEncoding)
    $flavor = if ($Lite) { '-portable-lite-windows-x64.zip' } elseif ($NoOCR) { '-no-ocr-windows-x64.zip' } else { '-windows-x64.zip' }
    $zipName = $projectName + '-v' + $Version + $flavor
    $zipPath = Join-Path $releaseDir $zipName
    Compress-Archive -Path (Join-Path $stageDir '*') -DestinationPath $zipPath -CompressionLevel Optimal -Force
    $contractFlavor = if ($FullRuntime) { 'Full' } elseif ($NoOCR) { 'NoOCR' } else { 'Lite' }
    & (Join-Path $PSScriptRoot 'tests\package_contract_tests.ps1') -Archive $zipPath -Flavor $contractFlavor
    Copy-Item -LiteralPath (Join-Path $stageDir $binaryName) -Destination (Join-Path $releaseDir $binaryName) -Force
    $zipHash = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToLowerInvariant()
    $checksumName = if ($Lite) { 'SHA256SUMS-lite.txt' } elseif ($NoOCR) { 'SHA256SUMS-no-ocr.txt' } else { 'SHA256SUMS.txt' }
    [System.IO.File]::WriteAllLines((Join-Path $releaseDir $checksumName), [string[]]@(
        ($exeHash + '  ' + $binaryName), ($dllHash + '  DesktopLive.dll'), ($qrDllHash + '  runtime/qr/QRCodeNative.dll'), ($zipHash + '  ' + $zipName)
    ), $checksumEncoding)
    Write-Output ('Release files: ' + $releaseDir)
} finally { Pop-Location }
