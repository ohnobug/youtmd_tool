param([ValidateSet('All','OCR','Recording','Live')][string]$Component='All',[switch]$SkipOcr)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$projectRoot = Split-Path -Parent $PSScriptRoot
$runtimeRoot = Join-Path $projectRoot 'runtime'
New-Item -ItemType Directory -Path $runtimeRoot -Force | Out-Null
$needOcr = !$SkipOcr -and $Component -in @('All','OCR')
$needEncoder = $Component -in @('All','Recording','Live')
$needLive = $Component -in @('All','Live')
if ($needOcr) {
    & (Join-Path $PSScriptRoot 'setup-native-ocr.ps1') -ProjectRoot $projectRoot
}
if ($needEncoder) {
    $mediaFoundation = Join-Path $env:SystemRoot 'System32\mfreadwrite.dll'
    if (!(Test-Path -LiteralPath $mediaFoundation)) {
        Write-Output 'Windows Media Foundation is missing. Add Media Feature Pack under Optional features (Windows N).'
        Start-Process 'ms-settings:optionalfeatures'
        throw 'Media Feature Pack must be enabled in Windows before recording or streaming.'
    }
    Write-Output 'Recording uses Windows Media Foundation; no external encoder is required.'
}
if ($needLive) {
$liveRoot = Join-Path $runtimeRoot 'live'
New-Item -ItemType Directory -Path $liveRoot -Force | Out-Null
$manifest = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'live-runtime.json') -Raw | ConvertFrom-Json
Add-Type -AssemblyName System.IO.Compression.FileSystem
function Test-ComponentFile([string]$Name,[string]$Expected) {
    $path = Join-Path $liveRoot $Name
    return (Test-Path -LiteralPath $path) -and ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -eq $Expected)
}
function Copy-ArchiveFile([string]$ArchivePath,[string]$Pattern,[string]$Name,[string]$Expected='') {
    $archive = [IO.Compression.ZipFile]::OpenRead($ArchivePath)
    try {
        $entries = @($archive.Entries | Where-Object { $_.FullName.Replace('\','/') -match $Pattern })
        if ($entries.Count -ne 1) { throw ('Missing or ambiguous component: ' + $Name) }
        $temporary = Join-Path $liveRoot ($Name + '.' + [guid]::NewGuid().ToString('N') + '.tmp')
        $source = $entries[0].Open(); $destination = [IO.File]::Create($temporary)
        try { $source.CopyTo($destination) } finally { $source.Dispose(); $destination.Dispose() }
        if ($Expected -and ((Get-FileHash -LiteralPath $temporary -Algorithm SHA256).Hash -ne $Expected)) {
            Remove-Item -LiteralPath $temporary
            throw ('Component checksum failed: ' + $Name)
        }
        Move-Item -LiteralPath $temporary -Destination (Join-Path $liveRoot $Name) -Force
    } finally { $archive.Dispose() }
}
$needLight = !(Test-ComponentFile 'lighttpd.exe' $manifest.lighttpd.exeSha256)
$needSrs = !(Test-ComponentFile 'srs.exe' $manifest.srs.exeSha256) -or !(Test-ComponentFile 'SRS-LICENSE.txt' $manifest.srs.licenseSha256)
if ($needLight -or $needSrs) {
    $offlineZip = @((Join-Path $projectRoot 'components\live-runtime-windows-x64.zip'),(Join-Path $projectRoot 'live-runtime-windows-x64.zip')) | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
    if ($offlineZip) {
        if (!$manifest.offline -or ((Get-FileHash -LiteralPath $offlineZip -Algorithm SHA256).Hash -ne $manifest.offline.sha256)) {
            throw 'Offline live component archive checksum failed; use the SRS component package matching this build.'
        }
        if ($needLight) {
            Copy-ArchiveFile $offlineZip '^lighttpd.exe$' 'lighttpd.exe' $manifest.lighttpd.exeSha256
            Copy-ArchiveFile $offlineZip '^lighttpd-LICENSE.txt$' 'lighttpd-LICENSE.txt'
        }
        if ($needSrs) {
            if (!(Test-ComponentFile 'srs.exe' $manifest.srs.exeSha256)) { Copy-ArchiveFile $offlineZip '^srs.exe$' 'srs.exe' $manifest.srs.exeSha256 }
            Copy-ArchiveFile $offlineZip '^SRS-LICENSE.txt$' 'SRS-LICENSE.txt' $manifest.srs.licenseSha256
        }
    } else {
        if ($needLight) {
            $lightZip = Join-Path $projectRoot ('components\'+$manifest.lighttpd.offlineFile)
            if (!(Test-Path -LiteralPath $lightZip)) { throw 'Native lighttpd package is missing. Fully extract the portable ZIP, including its components folder.' }
            if ((Get-FileHash -LiteralPath $lightZip -Algorithm SHA256).Hash -ne $manifest.lighttpd.offlineSha256) { throw 'lighttpd archive checksum failed.' }
            Copy-ArchiveFile $lightZip '^lighttpd.exe$' 'lighttpd.exe' $manifest.lighttpd.exeSha256
            Copy-ArchiveFile $lightZip '^lighttpd-LICENSE.txt$' 'lighttpd-LICENSE.txt'
        }
        if ($needSrs) {
            $srsZip = Join-Path $runtimeRoot 'SRS-Windows-x86_64.zip'
            Write-Output ('Downloading native SRS ' + $manifest.srs.version + '...')
            Invoke-WebRequest -Uri $manifest.srs.url -OutFile $srsZip -UseBasicParsing
            if ((Get-FileHash -LiteralPath $srsZip -Algorithm SHA256).Hash -ne $manifest.srs.sha256) { throw 'SRS archive checksum failed.' }
            Copy-ArchiveFile $srsZip '(^|/)objs/srs.exe$' 'srs.exe' $manifest.srs.exeSha256
            $license = Join-Path $liveRoot 'SRS-LICENSE.txt'
            Invoke-WebRequest -Uri $manifest.srs.licenseUrl -OutFile $license -UseBasicParsing
            if ((Get-FileHash -LiteralPath $license -Algorithm SHA256).Hash -ne $manifest.srs.licenseSha256) { throw 'SRS license checksum failed.' }
        }
    }
}
Write-Output ('Streaming uses native SRS ' + $manifest.srs.version + ' and lighttpd.')
}
Write-Output ('Runtime ready: ' + $runtimeRoot)
