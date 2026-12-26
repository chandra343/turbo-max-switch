#requires -Version 5.1
<#
    Install.ps1 — pasang Turbo MAX Switch di Windows 10/11
    Pakai:
        powershell -ExecutionPolicy Bypass -File .\Install.ps1
        powershell -ExecutionPolicy Bypass -File .\Install.ps1 -Desktop
#>
param([switch]$Desktop)

$ErrorActionPreference = 'Stop'

function Test-Admin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    (New-Object Security.Principal.WindowsPrincipal $id).IsInRole(
        [Security.Principal.WindowsBuiltInRole]::Administrator)
}
if (-not (Test-Admin)) {
    $args = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $PSCommandPath))
    if ($Desktop) { $args += '-Desktop' }
    Start-Process powershell.exe -Verb RunAs -ArgumentList $args
    exit
}

$src = Join-Path $PSScriptRoot 'TurboMax.ps1'
$core = Join-Path $PSScriptRoot 'TurboMax.Core.ps1'
if (-not (Test-Path $src))  { throw "TurboMax.ps1 tidak ditemukan di $PSScriptRoot" }
if (-not (Test-Path $core)) { throw "TurboMax.Core.ps1 tidak ditemukan di $PSScriptRoot" }

$dst = Join-Path $env:ProgramData 'TurboMax'
New-Item -ItemType Directory -Force -Path $dst | Out-Null
Copy-Item $src (Join-Path $dst 'TurboMax.ps1') -Force
Copy-Item $core (Join-Path $dst 'TurboMax.Core.ps1') -Force
Copy-Item (Join-Path $PSScriptRoot 'Uninstall.ps1') (Join-Path $dst 'Uninstall.ps1') -Force

$ws = New-Object -ComObject WScript.Shell
function New-Shortcut([string]$path) {
    $lnk = $ws.CreateShortcut($path)
    $lnk.TargetPath = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
    $lnk.Arguments = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}"' -f (Join-Path $dst 'TurboMax.ps1')
    $lnk.WorkingDirectory = $dst
    $lnk.IconLocation = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe,0"
    $lnk.Description = 'Turbo MAX Switch - satu tombol performa maksimum'
    $lnk.Save()
}
$startMenu = Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs\Turbo MAX Switch.lnk'
New-Shortcut $startMenu
if ($Desktop) {
    $desk = [Environment]::GetFolderPath('CommonDesktopDirectory')
    New-Shortcut (Join-Path $desk 'Turbo MAX Switch.lnk')
}

Write-Host ''
Write-Host 'Instalasi selesai.' -ForegroundColor Green
Write-Host ("  Aplikasi : {0}" -f (Join-Path $dst 'TurboMax.ps1'))
Write-Host ("  Shortcut : {0}" -f $startMenu)
Write-Host '  Pakai    : buka "Turbo MAX Switch" dari Start Menu (UAC akan muncul sekali)'
Write-Host '  CLI      : powershell -File TurboMax.ps1 -Mode on|off|status'
Write-Host ''
