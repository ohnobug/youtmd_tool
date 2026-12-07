param([string]$Version = '1.0.1', [switch]$SkipBuild)
& (Join-Path $PSScriptRoot 'package-release.ps1') -Version $Version -SkipBuild:$SkipBuild
