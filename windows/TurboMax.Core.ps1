#requires -Version 5.1
<#
    TurboMax.Core.ps1 — logika inti (tanpa UI, tanpa elevasi).
    Dipakai oleh TurboMax.ps1 (GUI/CLI) dan oleh docs/tests/windows-logic-test.ps1,
    sehingga perilakunya bisa diuji dengan powercfg/fsutil/netsh tiruan.

    Kebijakan yang dipasang saat ON:
      - power plan High Performance / Ultimate Performance
      - processor min & max state 100%, boost Aggressive, core parking min 100%
      - system cooling policy Active, disk never sleep
      - large system cache, TRIM aktif, TCP autotuning normal + RSS
    Snapshot nilai asli disimpan di %ProgramData%\TurboMax\snapshot.json.
#>

$script:DataRoot = if ($env:ProgramData) { $env:ProgramData } else { Join-Path ([IO.Path]::GetTempPath()) 'turbomax-data' }
$script:TurboDir   = Join-Path $script:DataRoot 'TurboMax'
$script:Snapshot   = Join-Path $script:TurboDir 'snapshot.json'
$script:SubProc    = '54533251-82be-4824-96c1-47b60b740d00'
$script:SubDisk    = '0012ee47-9041-4b5d-9b77-535fba8b1442'
$script:SetMax     = 'bc5038f7-23e0-4960-96da-33abaf5935ec'
$script:SetMin     = '893dee8e-2bef-41e0-89c6-b55d0929964c'
$script:SetBoost   = 'be337238-0d82-4146-a960-4f3749d470c7'
$script:SetParkMin = '0cc5b647-c1df-4637-891a-dec35c318583'
$script:SetCool    = '94d3a615-a899-4ac5-ae2b-e4d8f634367f'
$script:SetDiskIdle= '6738e2c4-e8a5-4a42-b16a-e040e769756e'
$script:PlanHigh   = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c'
$script:PlanUltra  = 'e9a42b02-d5df-448d-aa00-03f14749eb61'

function Initialize-TurboDir {
    New-Item -ItemType Directory -Force -Path $script:TurboDir | Out-Null
}

function Invoke-Tool {
    param([string]$Exe, [string[]]$Arguments)
    try {
        $out = & $Exe @Arguments 2>$null
        $script:LastExit = $LASTEXITCODE
        return $out
    } catch {
        $script:LastExit = 127
        return @()
    }
}

function Get-PowerValue {
    param([string]$Sub, [string]$Setting, [string]$Kind = 'AC')
    $out = Invoke-Tool 'powercfg.exe' @('/query', 'SCHEME_CURRENT', $Sub, $Setting)
    $line = $out | Select-String "Current $Kind Power Setting Index" | Select-Object -First 1
    if ($line -and $line.ToString() -match '(0x[0-9a-fA-F]+)') {
        return [Convert]::ToInt32($Matches[1], 16)
    }
    return $null
}

function Set-PowerValue {
    param([string]$Sub, [string]$Setting, [int]$Value)
    Invoke-Tool 'powercfg.exe' @('/setacvalueindex', 'SCHEME_CURRENT', $Sub, $Setting, "$Value") | Out-Null
    Invoke-Tool 'powercfg.exe' @('/setdcvalueindex', 'SCHEME_CURRENT', $Sub, $Setting, "$Value") | Out-Null
}

function Get-ActiveScheme {
    $out = Invoke-Tool 'powercfg.exe' @('/getactivescheme')
    if ($out -match '([0-9a-fA-F-]{36})') { return $Matches[1] }
    return ''
}

function Get-SchemeName {
    param([string]$Guid)
    if (-not $Guid) { return 'n/a' }
    $out = Invoke-Tool 'powercfg.exe' @('/list', $Guid)
    if ($out -match '\((.*)\)') { return $Matches[1] }
    return $Guid
}

function Get-MemoryUsageBehavior {
    $out = Invoke-Tool 'fsutil.exe' @('behavior', 'query', 'memoryusage')
    $text = ($out | Out-String)
    if ($text -match '(\d+)') { return [int]$Matches[1] }
    return $null
}

function Test-TrimEnabled {
    $out = Invoke-Tool 'fsutil.exe' @('behavior', 'query', 'DisableDeleteNotify')
    $text = ($out | Out-String)
    return ($text -match '=\s*0')
}

function Save-Snapshot {
    Initialize-TurboDir
    $data = [ordered]@{
        scheme   = Get-ActiveScheme
        max      = Get-PowerValue $script:SubProc $script:SetMax
        min      = Get-PowerValue $script:SubProc $script:SetMin
        boost    = Get-PowerValue $script:SubProc $script:SetBoost
        park     = Get-PowerValue $script:SubProc $script:SetParkMin
        cool     = Get-PowerValue $script:SubProc $script:SetCool
        disk     = Get-PowerValue $script:SubDisk $script:SetDiskIdle
        memusage = Get-MemoryUsageBehavior
    }
    $data | ConvertTo-Json | Set-Content -Path $script:Snapshot -Encoding UTF8
}

function Restore-Snapshot {
    if (-not (Test-Path $script:Snapshot)) { return }
    $s = Get-Content $script:Snapshot -Raw | ConvertFrom-Json
    $map = @(
        @($script:SubProc, $script:SetMax, $s.max),
        @($script:SubProc, $script:SetMin, $s.min),
        @($script:SubProc, $script:SetBoost, $s.boost),
        @($script:SubProc, $script:SetParkMin, $s.park),
        @($script:SubProc, $script:SetCool, $s.cool),
        @($script:SubDisk, $script:SetDiskIdle, $s.disk)
    )
    foreach ($pair in $map) {
        if ($null -ne $pair[2]) { Set-PowerValue $pair[0] $pair[1] ([int]$pair[2]) }
    }
    if ($s.scheme) { Invoke-Tool 'powercfg.exe' @('/setactive', $s.scheme) | Out-Null }
    if ($null -ne $s.memusage) { Invoke-Tool 'fsutil.exe' @('behavior', 'set', 'memoryusage', "$($s.memusage)") | Out-Null }
    $script:TurboState = 'off'
    Remove-Item $script:Snapshot -Force
}

function Enable-Turbo {
    Initialize-TurboDir
    Save-Snapshot

    $ultra = Invoke-Tool 'powercfg.exe' @('/list', $script:PlanUltra)
    if ($script:LastExit -eq 0 -and $ultra) {
        Invoke-Tool 'powercfg.exe' @('/setactive', $script:PlanUltra) | Out-Null
    } else {
        Invoke-Tool 'powercfg.exe' @('/setactive', $script:PlanHigh) | Out-Null
    }

    Set-PowerValue $script:SubProc $script:SetMin 100
    Set-PowerValue $script:SubProc $script:SetMax 100
    Set-PowerValue $script:SubProc $script:SetBoost 2
    Set-PowerValue $script:SubProc $script:SetParkMin 100
    Set-PowerValue $script:SubProc $script:SetCool 1
    Set-PowerValue $script:SubDisk $script:SetDiskIdle 0
    Invoke-Tool 'powercfg.exe' @('/setactive', 'SCHEME_CURRENT') | Out-Null

    Invoke-Tool 'fsutil.exe' @('behavior', 'set', 'memoryusage', '2') | Out-Null
    Invoke-Tool 'fsutil.exe' @('behavior', 'set', 'DisableDeleteNotify', '0') | Out-Null
    Invoke-Tool 'netsh.exe' @('int', 'tcp', 'set', 'global', 'autotuninglevel=normal') | Out-Null
    Invoke-Tool 'netsh.exe' @('int', 'tcp', 'set', 'global', 'rss=enabled') | Out-Null
    'on' | Set-Content -Path (Join-Path $script:TurboDir 'state') -Encoding ASCII
}

function Disable-Turbo {
    Restore-Snapshot
    'off' | Set-Content -Path (Join-Path $script:TurboDir 'state') -Encoding ASCII
}

function Get-TurboState {
    if (Test-Path $script:Snapshot) { return 'on' }
    return 'off'
}

function Get-CpuInfo {
    $cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
    $max = [double]$cpu.MaxClockSpeed
    $perf = 0.0
    try {
        $perf = [double](Get-Counter '\Processor Information(_Total)\% Processor Performance' -ErrorAction Stop).CounterSamples[0].CookedValue
    } catch { }
    $mhz = [int](($perf / 100.0) * $max)
    if ($mhz -le 0) { $mhz = [int]$cpu.CurrentClockSpeed }
    $load = 0
    try { $load = [int](Get-Counter '\Processor Information(_Total)\% Processor Time' -ErrorAction Stop).CounterSamples[0].CookedValue } catch { }
    return @{ mhz = $mhz; max = [int]$max; load = $load; name = $cpu.Name }
}
