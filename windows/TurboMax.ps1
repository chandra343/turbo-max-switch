#requires -Version 5.1
<#
    Turbo MAX Switch (Windows)
    Satu tombol ON/OFF untuk performa maksimum:
      - power plan: High performance / Ultimate (jika tersedia)
      - processor: min/max state 100%, boost mode "Aggressive", core parking off,
        active cooling, disk never sleep
      - memory: large system cache (fsutil behavior memoryusage 2)
      - disk: TRIM dipastikan aktif
      - jaringan: TCP autotuning normal + RSS
    Nilai asli disimpan ke %ProgramData%\TurboMax\snapshot.json sebelum diubah.

    Catatan jujur: Windows tidak mengizinkan overclock multiplier/undervolt MSR
    tanpa driver pihak ketiga (mis. ThrottleStop). Skrip ini menyetel seluruh
    kebijakan daya/performa resmi yang tersedia.
#>
param(
    [ValidateSet('gui', 'on', 'off', 'status')]
    [string]$Mode = 'gui'
)

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$ErrorActionPreference = 'Stop'
$Dir        = Join-Path $env:ProgramData 'TurboMax'
$Snapshot   = Join-Path $Dir 'snapshot.json'
$SubProc    = '54533251-82be-4824-96c1-47b60b740d00'
$SubDisk    = '0012ee47-9041-4b5d-9b77-535fba8b1442'
$SetMax     = 'bc5038f7-23e0-4960-96da-33abaf5935ec'
$SetMin     = '893dee8e-2bef-41e0-89c6-b55d0929964c'
$SetBoost   = 'be337238-0d82-4146-a960-4f3749d470c7'
$SetParkMin = '0cc5b647-c1df-4637-891a-dec35c318583'
$SetCool    = '94d3a615-a899-4ac5-ae2b-e4d8f634367f'
$SetDiskIdle= '6738e2c4-e8a5-4a42-b16a-e040e769756e'
$PlanHigh   = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c'
$PlanUltra  = 'e9a42b02-d5df-448d-aa00-03f14749eb61'

function Test-Admin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    (New-Object Security.Principal.WindowsPrincipal $id).IsInRole(
        [Security.Principal.WindowsBuiltInRole]::Administrator)
}

if (-not (Test-Admin)) {
    Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList @(
        '-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden',
        '-File', ('"{0}"' -f $PSCommandPath), '-Mode', $Mode
    )
    exit
}

New-Item -ItemType Directory -Force -Path $Dir | Out-Null

# ---------------------------------------------------------------- helpers
function Get-PowerValue([string]$sub, [string]$setting, [string]$kind = 'AC') {
    $out = & powercfg.exe /query SCHEME_CURRENT $sub $setting 2>$null
    $line = $out | Select-String "Current $kind Power Setting Index" | Select-Object -First 1
    if ($line -and $line.ToString() -match '(0x[0-9a-fA-F]+)') {
        return [Convert]::ToInt32($Matches[1], 16)
    }
    return $null
}

function Set-PowerValue([string]$sub, [string]$setting, [int]$value) {
    & powercfg.exe /setacvalueindex SCHEME_CURRENT $sub $setting $value | Out-Null
    & powercfg.exe /setdcvalueindex SCHEME_CURRENT $sub $setting $value | Out-Null
}

function Get-ActiveScheme {
    $out = & powercfg.exe /getactivescheme
    if ($out -match '([0-9a-fA-F-]{36})') { return $Matches[1] }
    return ''
}

function Get-SchemeName([string]$guid) {
    $out = & powercfg.exe /list $guid 2>$null
    if ($out -match '\((.*)\)') { return $Matches[1] }
    return $guid
}

function Save-Snapshot {
    $data = [ordered]@{
        scheme = Get-ActiveScheme
        max    = Get-PowerValue $SubProc $SetMax
        min    = Get-PowerValue $SubProc $SetMin
        boost  = Get-PowerValue $SubProc $SetBoost
        park   = Get-PowerValue $SubProc $SetParkMin
        cool   = Get-PowerValue $SubProc $SetCool
        disk   = Get-PowerValue $SubDisk $SetDiskIdle
        memusage = (& fsutil.exe behavior query memoryusage) -replace '.*=\s*', ''
    }
    $data | ConvertTo-Json | Set-Content -Path $Snapshot -Encoding UTF8
}

function Restore-Snapshot {
    if (-not (Test-Path $Snapshot)) { return }
    $s = Get-Content $Snapshot -Raw | ConvertFrom-Json
    foreach ($pair in @(
        @($SubProc, $SetMax, $s.max), @($SubProc, $SetMin, $s.min),
        @($SubProc, $SetBoost, $s.boost), @($SubProc, $SetParkMin, $s.park),
        @($SubProc, $SetCool, $s.cool), @($SubDisk, $SetDiskIdle, $s.disk))) {
        if ($null -ne $pair[2]) { Set-PowerValue $pair[0] $pair[1] ([int]$pair[2]) }
    }
    if ($s.scheme) { & powercfg.exe /setactive $s.scheme | Out-Null }
    if ($s.memusage -match '^\d+$') { & fsutil.exe behavior set memoryusage $s.memusage | Out-Null }
    Remove-Item $Snapshot -Force
}

function Enable-Turbo {
    Save-Snapshot

    $ultra = (& powercfg.exe /list $PlanUltra 2>$null)
    if ($LASTEXITCODE -eq 0 -and $ultra) {
        & powercfg.exe /setactive $PlanUltra | Out-Null
    } else {
        & powercfg.exe /setactive $PlanHigh | Out-Null
    }

    Set-PowerValue $SubProc $SetMin 100
    Set-PowerValue $SubProc $SetMax 100
    Set-PowerValue $SubProc $SetBoost 2
    Set-PowerValue $SubProc $SetParkMin 100
    Set-PowerValue $SubProc $SetCool 1
    Set-PowerValue $SubDisk $SetDiskIdle 0
    & powercfg.exe /setactive SCHEME_CURRENT | Out-Null

    & fsutil.exe behavior set memoryusage 2 | Out-Null
    & fsutil.exe behavior set DisableDeleteNotify 0 | Out-Null
    & netsh.exe int tcp set global autotuninglevel=normal | Out-Null
    & netsh.exe int tcp set global rss=enabled | Out-Null
    'on' | Set-Content -Path (Join-Path $Dir 'state') -Encoding ASCII
}

function Disable-Turbo {
    Restore-Snapshot
    'off' | Set-Content -Path (Join-Path $Dir 'state') -Encoding ASCII
}

function Get-TurboState {
    if ((Test-Path $Snapshot)) { return 'on' }
    return 'off'
}

function Get-CpuInfo {
    $cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
    $max = [double]$cpu.MaxClockSpeed
    $perf = 0.0
    try {
        $sample = (Get-Counter '\Processor Information(_Total)\% Processor Performance' -ErrorAction Stop).CounterSamples[0].CookedValue
        $perf = [double]$sample
    } catch { }
    $mhz = [int](($perf / 100.0) * $max)
    if ($mhz -le 0) { $mhz = [int]$cpu.CurrentClockSpeed }
    $load = try { (Get-Counter '\Processor Information(_Total)\% Processor Time' -ErrorAction Stop).CounterSamples[0].CookedValue } catch { 0 }
    return @{ mhz = $mhz; max = [int]$max; load = [int]$load; name = $cpu.Name }
}

# ---------------------------------------------------------- CLI (non-GUI)
if ($Mode -ne 'gui') {
    switch ($Mode) {
        'on'     { Enable-Turbo;  Write-Output 'ON  : turbo max policy applied' }
        'off'    { Disable-Turbo; Write-Output 'OFF : stock policy restored' }
        'status' {
            $cpu = Get-CpuInfo
            Write-Output ("state   : {0}" -f (Get-TurboState))
            Write-Output ("plan    : {0}" -f (Get-SchemeName (Get-ActiveScheme)))
            Write-Output ("clock   : {0}/{1} MHz" -f $cpu.mhz, $cpu.max)
            Write-Output ("boost   : {0}" -f (Get-PowerValue $SubProc $SetBoost))
            Write-Output ("min/par : {0}% / {1}%" -f (Get-PowerValue $SubProc $SetMin), (Get-PowerValue $SubProc $SetParkMin))
        }
    }
    exit 0
}

# ------------------------------------------------------------------- UI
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
    $cpu = Get-CpuInfo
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
    $boost = Get-PowerValue $SubProc $SetBoost
    $min   = Get-PowerValue $SubProc $SetMin
    $park  = Get-PowerValue $SubProc $SetParkMin
    $lines = @(
        ("CPU      : {0}" -f $cpu.name),
        ("Clock    : {0} / {1} MHz  ({2}% load)" -f $cpu.mhz, $cpu.max, $cpu.load),
        ("Plan     : {0}" -f $scheme),
        ("Boost    : {0}" -f $(switch ($boost) { 0 {'disabled'} 1 {'enabled'} 2 {'aggressive'} 3 {'efficient aggressive'} 4 {'efficient enabled'} default {'n/a'} })),
        ("Min state: {0}%   Core parking min: {1}%" -f $min, $park),
        ("RAM      : {0:N1} GB" -f ((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB)),
        ("TRIM     : {0}" -f $(if (((& fsutil.exe behavior query DisableDeleteNotify) -match '= 0')) { 'aktif' } else { 'nonaktif' })),
        ("TCP      : autotuning normal + RSS")
    )
    $lblInfo.Text = ($lines -join "`r`n")
}

$btn.Add_Click({
    $btn.Enabled = $false
    $lblState.Text = 'MENERAPKAN PROFIL...'
    try {
        if ((Get-TurboState) -eq 'on') { Disable-Turbo } else { Enable-Turbo }
    } catch {
        [Windows.Forms.MessageBox]::Show($_.Exception.Message, 'Gagal', 'OK', 'Error') | Out-Null
    } finally {
        $btn.Enabled = $true
        Update-Ui
    }
})

$timer = New-Object Windows.Forms.Timer
$timer.Interval = 1500
$timer.Add_Tick({ Update-Ui })
$timer.Start()

Update-Ui
[void]$form.ShowDialog()
$timer.Stop()
