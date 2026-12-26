#requires -Version 5.1
<#
    windows-logic-test.ps1 — uji logika inti Turbo MAX Switch TANPA Windows.
    powercfg.exe / fsutil.exe / netsh.exe diganti tiruan (mock) yang mencatat
    setiap panggilan, sehingga kita bisa memastikan perintah yang dikirim benar,
    snapshot dibuat, dan rollback memakai nilai asli.

    Jalankan: pwsh -NoProfile -File docs/tests/windows-logic-test.ps1
#>

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$core = Join-Path $root 'windows/TurboMax.Core.ps1'
$tmp  = Join-Path ([IO.Path]::GetTempPath()) ("turbomax-test-" + [Guid]::NewGuid().ToString('N'))
$bin  = Join-Path $tmp 'bin'
$state= Join-Path $tmp 'state'
New-Item -ItemType Directory -Force -Path $bin, $state | Out-Null

$env:ProgramData = $tmp
$env:MOCK_STATE_DIR = $state
$env:PATH = $bin + [IO.Path]::PathSeparator + $env:PATH

$powercfg = @'
#!/usr/bin/env bash
ST="$MOCK_STATE_DIR"
echo "powercfg $*" >> "$ST/calls.log"
cmd="$1"; shift
case "$cmd" in
  /getactivescheme)
    echo "Power Scheme GUID: 381b4222-f694-41f0-9685-ff5bb260df2e  (Balanced)"
    exit 0 ;;
  /list)
    guid="$1"
    if [ "$guid" = "e9a42b02-d5df-448d-aa00-03f14749eb61" ]; then
      echo "The power scheme is not found."; exit 1
    fi
    echo "Power Scheme GUID: $guid  (High performance)"; exit 0 ;;
  /query)
    sub="$2"; set="$3"
    a=$(cat "$ST/AC_${sub}_${set}" 2>/dev/null || echo 5)
    d=$(cat "$ST/DC_${sub}_${set}" 2>/dev/null || echo 7)
    echo "  Current AC Power Setting Index: 0x$(printf %08x "$a")"
    echo "  Current DC Power Setting Index: 0x$(printf %08x "$d")"
    exit 0 ;;
  /setacvalueindex)
    sub="$2"; set="$3"; val="$4"
    echo "$val" > "$ST/AC_${sub}_${set}"; echo "AC set ${sub}/${set}=${val}"; exit 0 ;;
  /setdcvalueindex)
    sub="$2"; set="$3"; val="$4"
    echo "$val" > "$ST/DC_${sub}_${set}"; echo "DC set ${sub}/${set}=${val}"; exit 0 ;;
  /setactive)
    echo "active=$1" >> "$ST/active.log"; exit 0 ;;
  *) exit 0 ;;
esac
'@

$fsutil = @'
#!/usr/bin/env bash
ST="$MOCK_STATE_DIR"
echo "fsutil $*" >> "$ST/calls.log"
case "$1 $2" in
  "behavior query")
    case "$3" in
      memoryusage) v=$(cat "$ST/memusage" 2>/dev/null || echo 1); echo "Memory usage behavior: $v (default)" ;;
      DisableDeleteNotify) v=$(cat "$ST/ddn" 2>/dev/null || echo 1); echo "NTFS DisableDeleteNotify = $v  (Disabled)" ;;
    esac ;;
  "behavior set")
    echo "$4" > "$ST/$3"; echo "set $3=$4" ;;
esac
exit 0
'@

$netsh = @'
#!/usr/bin/env bash
ST="$MOCK_STATE_DIR"
echo "netsh $*" >> "$ST/calls.log"
exit 0
'@

foreach ($pair in @(@('powercfg.exe', $powercfg), @('fsutil.exe', $fsutil), @('netsh.exe', $netsh))) {
    $path = Join-Path $bin $pair[0]
    Set-Content -Path $path -Value $pair[1] -NoNewline
    & chmod +x $path
}

. $core

$fail = 0
function Check([string]$name, [bool]$ok, [string]$detail = '') {
    if ($ok) { Write-Output ("PASS  {0}" -f $name) }
    else { $script:fail++; Write-Output ("FAIL  {0}  {1}" -f $name, $detail) }
}
function Get-Calls { Get-Content (Join-Path $state 'calls.log') -ErrorAction SilentlyContinue }

# --- 1. keadaan awal -------------------------------------------------------
Check 'state awal = off' ((Get-TurboState) -eq 'off')

# --- 2. ON -----------------------------------------------------------------
Enable-Turbo
Check 'snapshot dibuat' (Test-Path (Join-Path $tmp 'TurboMax/snapshot.json'))
Check 'state = on' ((Get-TurboState) -eq 'on')

$calls = Get-Calls
$joined = ($calls -join "`n")
Check 'plan High dipilih (Ultimate tidak ada -> fallback)' ($joined -match 'setactive 8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c')
Check 'processor min state = 100' ($joined -match '/setacvalueindex SCHEME_CURRENT 54533251-82be-4824-96c1-47b60b740d00 893dee8e-2bef-41e0-89c6-b55d0929964c 100')
Check 'processor max state = 100' ($joined -match '/setacvalueindex SCHEME_CURRENT 54533251-82be-4824-96c1-47b60b740d00 bc5038f7-23e0-4960-96da-33abaf5935ec 100')
Check 'boost mode = 2 (aggressive)' ($joined -match '/setacvalueindex SCHEME_CURRENT 54533251-82be-4824-96c1-47b60b740d00 be337238-0d82-4146-a960-4f3749d470c7 2')
Check 'core parking min = 100' ($joined -match '/setacvalueindex SCHEME_CURRENT 54533251-82be-4824-96c1-47b60b740d00 0cc5b647-c1df-4637-891a-dec35c318583 100')
Check 'cooling policy = 1 (active)' ($joined -match '/setacvalueindex SCHEME_CURRENT 54533251-82be-4824-96c1-47b60b740d00 94d3a615-a899-4ac5-ae2b-e4d8f634367f 1')
Check 'disk never sleep = 0' ($joined -match '/setacvalueindex SCHEME_CURRENT 0012ee47-9041-4b5d-9b77-535fba8b1442 6738e2c4-e8a5-4a42-b16a-e040e769756e 0')
Check 'DC values juga diset' ($joined -match '/setdcvalueindex SCHEME_CURRENT 54533251-82be-4824-96c1-47b60b740d00 893dee8e-2bef-41e0-89c6-b55d0929964c 100')
Check 'memoryusage = 2 (large cache)' ($joined -match 'fsutil behavior set memoryusage 2')
Check 'TRIM dipastikan aktif' ($joined -match 'fsutil behavior set DisableDeleteNotify 0')
Check 'TCP autotuning normal' ($joined -match 'netsh int tcp set global autotuninglevel=normal')
Check 'RSS enabled' ($joined -match 'netsh int tcp set global rss=enabled')

$snap = Get-Content (Join-Path $tmp 'TurboMax/snapshot.json') -Raw | ConvertFrom-Json
Check 'snapshot menyimpan nilai asli (min=5 default mock)' ($snap.min -eq 5)
Check 'snapshot menyimpan scheme asli' ($snap.scheme -eq '381b4222-f694-41f0-9685-ff5bb260df2e')
Check 'snapshot menyimpan memusage asli (1)' ($snap.memusage -eq 1)
Check 'Get-PowerValue membaca nilai baru (100)' ((Get-PowerValue '54533251-82be-4824-96c1-47b60b740d00' '893dee8e-2bef-41e0-89c6-b55d0929964c') -eq 100)

# --- 3. OFF ----------------------------------------------------------------
Remove-Item (Join-Path $state 'calls.log')
Disable-Turbo
$calls2 = ((Get-Calls) -join "`n")
Check 'snapshot dihapus setelah OFF' (-not (Test-Path (Join-Path $tmp 'TurboMax/snapshot.json')))
Check 'state = off' ((Get-TurboState) -eq 'off')
Check 'nilai asli dipulihkan (min=5)' ($calls2 -match '/setacvalueindex SCHEME_CURRENT 54533251-82be-4824-96c1-47b60b740d00 893dee8e-2bef-41e0-89c6-b55d0929964c 5')
Check 'scheme asli diaktifkan kembali' ($calls2 -match 'setactive 381b4222-f694-41f0-9685-ff5bb260df2e')
Check 'memoryusage kembali 1' ($calls2 -match 'fsutil behavior set memoryusage 1')
Check 'nilai sekarang kembali 5' ((Get-PowerValue '54533251-82be-4824-96c1-47b60b740d00' '893dee8e-2bef-41e0-89c6-b55d0929964c') -eq 5)

# --- 4. siklus 5x ----------------------------------------------------------
$ok = $true
for ($i = 1; $i -le 5; $i++) {
    Enable-Turbo
    if ((Get-TurboState) -ne 'on') { $ok = $false }
    Disable-Turbo
    if ((Get-TurboState) -ne 'off') { $ok = $false }
}
Check 'siklus ON/OFF 5x tetap konsisten' $ok

Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
Write-Output ''
if ($fail -eq 0) { Write-Output 'RESULT: ALL PASS'; exit 0 }
Write-Output ("RESULT: {0} FAIL" -f $fail)
exit 1
