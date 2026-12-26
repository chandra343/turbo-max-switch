#requires -Version 5.1
<#
    Uninstall.ps1 — lepas Turbo MAX Switch dan kembalikan kebijakan daya asli
#>
$ErrorActionPreference = 'Stop'

function Test-Admin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    (New-Object Security.Principal.WindowsPrincipal $id).IsInRole(
        [Security.Principal.WindowsBuiltInRole]::Administrator)
}
if (-not (Test-Admin)) {
    Start-Process powershell.exe -Verb RunAs -ArgumentList @(
        '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $PSCommandPath))
    exit
}

$dst = Join-Path $env:ProgramData 'TurboMax'
$main = Join-Path $dst 'TurboMax.ps1'
if (Test-Path $main) {
    Write-Host 'Mengembalikan kebijakan daya stok...'
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $main -Mode off | Out-Null
}

$startMenu = Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs\Turbo MAX Switch.lnk'
$desk = Join-Path ([Environment]::GetFolderPath('CommonDesktopDirectory')) 'Turbo MAX Switch.lnk'
Remove-Item $startMenu, $desk -Force -ErrorAction SilentlyContinue
Remove-Item $dst -Recurse -Force -ErrorAction SilentlyContinue
Write-Host 'Turbo MAX Switch dilepas.' -ForegroundColor Green
