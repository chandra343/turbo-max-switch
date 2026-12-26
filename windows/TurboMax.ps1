#requires -Version 5.1
<#
    Turbo MAX Switch (Windows) — GUI + CLI.
    Logika inti ada di TurboMax.Core.ps1 (bisa diuji terpisah).

    Pemakaian:
      powershell -File TurboMax.ps1                # GUI (UAC sekali)
      powershell -File TurboMax.ps1 -Mode on|off|status
#>
param(
    [ValidateSet('gui', 'on', 'off', 'status')]
    [string]$Mode = 'gui'
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'TurboMax.Core.ps1')

function Test-Admin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    (New-Object Security.Principal.WindowsPrincipal $id).IsInRole(
        [Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Test-HostIsWindows {
    return ($env:OS -eq 'Windows_NT')
}

if ((Test-HostIsWindows) -and -not (Test-Admin)) {
    Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList @(
        '-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden',
        '-File', ('"{0}"' -f $PSCommandPath), '-Mode', $Mode
    )
    exit
}

Initialize-TurboDir

# ---------------------------------------------------------- CLI (non-GUI)
if ($Mode -ne 'gui') {
    switch ($Mode) {
        'on'  { Enable-Turbo;  Write-Output 'ON  : turbo max policy applied' }
        'off' { Disable-Turbo; Write-Output 'OFF : stock policy restored' }
        'status' {
            if (Test-HostIsWindows) {
                $cpu = Get-CpuInfo
                $boost = Get-PowerValue $script:SubProc $script:SetBoost
                $min   = Get-PowerValue $script:SubProc $script:SetMin
                $park  = Get-PowerValue $script:SubProc $script:SetParkMin
                $scheme = Get-SchemeName (Get-ActiveScheme)
            } else {
                $cpu = @{ mhz = 0; max = 0; load = 0; name = 'n/a (non-Windows host)' }
                $boost = $null; $min = $null; $park = $null; $scheme = 'n/a'
            }
            Write-Output ("state   : {0}" -f (Get-TurboState))
            Write-Output ("plan    : {0}" -f $scheme)
            Write-Output ("clock   : {0}/{1} MHz" -f $cpu.mhz, $cpu.max)
            Write-Output ("boost   : {0}" -f $boost)
            Write-Output ("min/park: {0}% / {1}%" -f $min, $park)
            Write-Output ("trim    : {0}" -f $(if (Test-TrimEnabled) { 'on' } else { 'off' }))
        }
    }
    exit 0
}

# ------------------------------------------------------------------- UI
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$fontBig   = New-Object Drawing.Font('Segoe UI', 30, [Drawing.FontStyle]::Bold)
$fontTitle = New-Object Drawing.Font('Segoe UI', 17, [Drawing.FontStyle]::Bold)
$fontSmall = New-Object Drawing.Font('Segoe UI', 8.5)

$form = New-Object Windows.Forms.Form
$form.Text = 'Turbo MAX Switch'
$form.ClientSize = New-Object Drawing.Size(430, 590)
$form.BackColor = [Drawing.Color]::FromArgb(14, 17, 22)
$form.StartPosition = 'CenterScreen'
$form.FormBorderStyle = 'FixedSingle'
$form.MaximizeBox = $false

$lblTitle = New-Object Windows.Forms.Label
$lblTitle.Text = 'TURBO MAX'
$lblTitle.Font = $fontTitle
$lblTitle.ForeColor = [Drawing.Color]::FromArgb(232, 238, 247)
$lblTitle.AutoSize = $true
$lblTitle.Location = New-Object Drawing.Point(28, 22)
$form.Controls.Add($lblTitle)

$lblSub = New-Object Windows.Forms.Label
$lblSub.Text = 'CPU - RAM - SSD - NET  (Windows power policy)'
$lblSub.Font = $fontSmall
$lblSub.ForeColor = [Drawing.Color]::FromArgb(125, 136, 152)
$lblSub.AutoSize = $true
$lblSub.Location = New-Object Drawing.Point(30, 56)
$form.Controls.Add($lblSub)

$btn = New-Object Windows.Forms.Button
$btn.Text = 'OFF'
$btn.Font = $fontBig
$btn.Size = New-Object Drawing.Size(190, 190)
$btn.Location = New-Object Drawing.Point(120, 92)
$btn.FlatStyle = 'Flat'
$btn.FlatAppearance.BorderSize = 2
$btn.BackColor = [Drawing.Color]::FromArgb(27, 35, 48)
$btn.ForeColor = [Drawing.Color]::FromArgb(138, 151, 168)
$btn.Cursor = [Windows.Forms.Cursors]::Hand
$form.Controls.Add($btn)

$lblState = New-Object Windows.Forms.Label
$lblState.Text = 'MEMBACA STATUS...'
$lblState.Font = New-Object Drawing.Font('Segoe UI', 9.5, [Drawing.FontStyle]::Bold)
$lblState.ForeColor = [Drawing.Color]::FromArgb(151, 163, 178)
$lblState.TextAlign = 'MiddleCenter'
$lblState.Size = New-Object Drawing.Size(430, 24)
$lblState.Location = New-Object Drawing.Point(0, 296)
$form.Controls.Add($lblState)

$box = New-Object Windows.Forms.Panel
$box.BackColor = [Drawing.Color]::FromArgb(22, 28, 37)
$box.Size = New-Object Drawing.Size(370, 196)
$box.Location = New-Object Drawing.Point(30, 332)
$form.Controls.Add($box)

$lblInfo = New-Object Windows.Forms.Label
$lblInfo.Font = New-Object Drawing.Font('Consolas', 9)
$lblInfo.ForeColor = [Drawing.Color]::FromArgb(220, 230, 242)
$lblInfo.Size = New-Object Drawing.Size(346, 180)
$lblInfo.Location = New-Object Drawing.Point(12, 10)
$box.Controls.Add($lblInfo)

$lblNote = New-Object Windows.Forms.Label
$lblNote.Text = "Plafon hardware bergantung CPU/BIOS.`nWindows: kebijakan daya (tanpa MSR/undervolt)."
$lblNote.Font = $fontSmall
$lblNote.ForeColor = [Drawing.Color]::FromArgb(92, 103, 117)
$lblNote.TextAlign = 'MiddleCenter'
$lblNote.Size = New-Object Drawing.Size(380, 34)
$lblNote.Location = New-Object Drawing.Point(25, 540)
$form.Controls.Add($lblNote)

function Update-Ui {
    $state = Get-TurboState
    $scheme = Get-SchemeName (Get-ActiveScheme)
    if ($state -eq 'on') {
        $btn.Text = 'ON'
        $btn.BackColor = [Drawing.Color]::FromArgb(15, 59, 38)
        $btn.FlatAppearance.BorderColor = [Drawing.Color]::FromArgb(46, 204, 113)
        $btn.ForeColor = [Drawing.Color]::FromArgb(126, 242, 176)
        $lblState.Text = 'TURBO MAX AKTIF'
        $lblState.ForeColor = [Drawing.Color]::FromArgb(74, 222, 128)
    } else {
        $btn.Text = 'OFF'
        $btn.BackColor = [Drawing.Color]::FromArgb(27, 35, 48)
        $btn.FlatAppearance.BorderColor = [Drawing.Color]::FromArgb(42, 54, 70)
        $btn.ForeColor = [Drawing.Color]::FromArgb(138, 151, 168)
        $lblState.Text = 'STOK / HEMAT DAYA'
        $lblState.ForeColor = [Drawing.Color]::FromArgb(151, 163, 178)
    }
    $boost = Get-PowerValue $script:SubProc $script:SetBoost
    $min   = Get-PowerValue $script:SubProc $script:SetMin
    $park  = Get-PowerValue $script:SubProc $script:SetParkMin
    $boostText = switch ($boost) {
        0 { 'disabled' } 1 { 'enabled' } 2 { 'aggressive' }
        3 { 'efficient aggressive' } 4 { 'efficient enabled' } default { 'n/a' }
    }
    $ram = try { (Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB } catch { 0 }
    $lines = @(
        ("CPU      : {0}" -f $(if ($env:OS -eq 'Windows_NT') { (Get-CpuInfo).name } else { 'n/a' })),
        ("Plan     : {0}" -f $scheme),
        ("Boost    : {0}" -f $boostText),
        ("Min state: {0}%   Core parking min: {1}%" -f $min, $park),
        ("RAM      : {0:N1} GB" -f $ram),
        ("TRIM     : {0}" -f $(if (Test-TrimEnabled) { 'aktif' } else { 'nonaktif' })),
        ("TCP      : autotuning normal + RSS")
    )
    $lblInfo.Text = ($lines -join "`r`n")
}

$btn.Add_Click({
    if ((Get-TurboState) -eq 'on') { Disable-Turbo } else { Enable-Turbo }
    Update-Ui
})

$timer = New-Object Windows.Forms.Timer
$timer.Interval = 1500
$timer.Add_Tick({ Update-Ui })
$timer.Start()

Update-Ui
[void]$form.ShowDialog()
$timer.Stop()
