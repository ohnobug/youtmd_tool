param([string]$Version = '1.1.7', [switch]$SkipBuild)
& (Join-Path $PSScriptRoot 'package-release.ps1') -Version $Version -SkipBuild:$SkipBuild
