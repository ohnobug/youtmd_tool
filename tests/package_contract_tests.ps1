param([Parameter(Mandatory=$true)][string]$Archive,[ValidateSet('Lite','Full','NoOCR')][string]$Flavor='Lite')
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip=[IO.Compression.ZipFile]::OpenRead((Resolve-Path -LiteralPath $Archive).Path)
try{
 $paths=@($zip.Entries | Where-Object Name | ForEach-Object {$_.FullName.Replace('\','/')})
 foreach($required in @('Youtmd.exe','DesktopLive.dll','portable.ini','runtime/live/srs.exe','runtime/live/SRS-LICENSE.txt','runtime/qr/QRCodeNative.dll','web/viewer.html','web/reader.js','web/viewer-i18n.js','web/control.js','web/newviewer-canvas.js','assets/youtmd.ico','assets/brand/youtmd-mark.svg')){
  if($required -cnotin $paths){throw "Missing required offline component: $required"}
 }
 if($paths | Where-Object {$_ -match '^(data|recordings|screenshots|sessions|share_data)/'}){throw 'Personal data must not be packaged'}
 if($paths | Where-Object {$_ -match '(^|/)(python|lighttpd|ffmpeg)(/|\.exe)|\.(py|pyc|pyd)$'}){throw 'Unexpected runtime dependency'}
 $hasOCR='runtime/ocr/YoutmdOCR.dll' -cin $paths
 if(($Flavor -eq 'Full') -ne $hasOCR){throw 'Installed OCR payload does not match the selected flavor'}
 $hasModels='components/ocr-int8-models.zip' -cin $paths
 if(($Flavor -eq 'Full') -ne $hasModels){throw 'OCR weights do not match the selected flavor'}
 $srs=$zip.Entries | Where-Object {$_.FullName.Replace('\','/') -ceq 'runtime/live/srs.exe'}
 $stream=$srs.Open()
 try{
  $header=New-Object byte[] 2
  if($stream.Read($header,0,2) -ne 2 -or $header[0] -ne 0x4D -or $header[1] -ne 0x5A){throw 'Bundled SRS is not a Windows executable'}
 }finally{$stream.Dispose()}
 Write-Output "PASS $Flavor offline package: executable, capture/QR assets, built-in SRS and license, OCR separation, no personal data or Python/FFmpeg."
}finally{$zip.Dispose()}
