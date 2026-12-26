#!/bin/bash
# linux-verify.sh — bukti fungsional: ON mengubah semua lapisan, OFF mengembalikan persis.
# Jalankan sebagai root: sudo ./docs/tests/linux-verify.sh
set -u
LIB=/usr/local/lib/cpu-oc
FAIL=0
pass() { printf 'PASS  %s\n' "$1"; }
fail() { FAIL=$((FAIL+1)); printf 'FAIL  %s  (%s)\n' "$1" "${2:-}"; }
check() { [ "$1" = "$2" ] && pass "$3" || fail "$3" "harap=$2 dapat=$1"; }

[ "$(id -u)" -eq 0 ] || { echo "butuh root"; exit 2; }

cur_thp()    { sed -n 's/.*\[\(.*\)\].*/\1/p' /sys/kernel/mm/transparent_hugepage/enabled 2>/dev/null; }
cur_sched()  { sed -n 's/.*\[\(.*\)\].*/\1/p' "/sys/block/$1/queue/scheduler" 2>/dev/null; }
cur_ra()     { cat "/sys/block/$1/queue/read_ahead_kb" 2>/dev/null; }
cur_gov()    { cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null; }
cur_sys()    { sysctl -n "$1" 2>/dev/null; }
cur_max()    { cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_max_freq 2>/dev/null; }

snapshot_state() {
    cat <<EOF
gov=$(cur_gov)
thp=$(cur_thp)
thpdef=$(sed -n 's/.*\[\(.*\)\].*/\1/p' /sys/kernel/mm/transparent_hugepage/defrag 2>/dev/null)
sw=$(cur_sys vm.swappiness)
dr=$(cur_sys vm.dirty_ratio)
dbg=$(cur_sys vm.dirty_background_ratio)
dec=$(cur_sys vm.dirty_expire_centisecs)
dwc=$(cur_sys vm.dirty_writeback_centisecs)
vcp=$(cur_sys vm.vfs_cache_pressure)
sda=$(cur_sched sda)
rasda=$(cur_ra sda)
sdb=$(cur_sched sdb)
rasdb=$(cur_ra sdb)
fo=$(cur_sys net.ipv4.tcp_fastopen)
mtp=$(cur_sys net.ipv4.tcp_mtu_probing)
bl=$(cur_sys net.core.netdev_max_backlog)
EOF
}

echo "== baseline =="
BASELINE=$(snapshot_state)
echo "$BASELINE"

echo
echo "== ON =="
"$LIB/oc-apply.sh" >/tmp/oc-verify-on.log 2>&1; rc=$?
check "$rc" 0 "apply exit 0"
MAXCPU=$(cat /sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_max_freq)
check "$(cur_max)" "$MAXCPU" "plafon freq = cpuinfo_max ($MAXCPU)"
check "$(cur_thp)" "always" "THP always"
check "$(cur_sys vm.swappiness)" "150" "swappiness 150"
check "$(cur_sys vm.dirty_ratio)" "10" "dirty_ratio 10"
check "$(cur_sys vm.dirty_background_ratio)" "5" "dirty_background_ratio 5"
check "$(cur_sched sda)" "none" "scheduler sda none"
check "$(cur_ra sda)" "256" "read_ahead sda 256"
check "$(cur_sys net.ipv4.tcp_fastopen)" "3" "tcp_fastopen 3"
check "$(cur_sys net.ipv4.tcp_mtu_probing)" "1" "tcp_mtu_probing 1"
check "$(cur_sys net.core.netdev_max_backlog)" "8192" "netdev_max_backlog 8192"
check "$(cat /run/cpu-oc.state 2>/dev/null)" "on" "state file = on"
if command -v intel-undervolt >/dev/null 2>&1; then
    UV=$(intel-undervolt read 2>/dev/null | awk '/CPU \(0\)/ {print $3}')
    [ -n "$UV" ] && [ "$UV" != "0.00" ] && pass "undervolt CPU terpasang ($UV mV)" || fail "undervolt CPU" "baca=$UV"
fi
GOV=$(cur_gov)
pass "governor saat ON = $GOV"

echo
echo "== OFF =="
"$LIB/oc-revert.sh" >/tmp/oc-verify-off.log 2>&1; rc=$?
check "$rc" 0 "revert exit 0"
AFTER=$(snapshot_state)
if [ "$BASELINE" = "$AFTER" ]; then
    pass "semua nilai kembali identik dengan baseline (16 parameter)"
else
    fail "restore identik baseline" "beda: $(diff <(printf '%s\n' "$BASELINE") <(printf '%s\n' "$AFTER") | tr '\n' ' ')"
fi
check "$(cat /run/cpu-oc.state 2>/dev/null)" "off" "state file = off"

echo
echo "== siklus 5x =="
CYCLE_OK=1
B_THP=$(printf '%s\n' "$BASELINE" | sed -n 's/^thp=//p')
B_SDA=$(printf '%s\n' "$BASELINE" | sed -n 's/^sda=//p')
for i in 1 2 3 4 5; do
    "$LIB/oc-apply.sh" >/dev/null 2>&1 || CYCLE_OK=0
    [ "$(cur_thp)" = "always" ] || CYCLE_OK=0
    [ "$(cur_sched sda)" = "none" ] || CYCLE_OK=0
    "$LIB/oc-revert.sh" >/dev/null 2>&1 || CYCLE_OK=0
    [ "$(cur_thp)" = "$B_THP" ] || CYCLE_OK=0
    [ "$(cur_sched sda)" = "$B_SDA" ] || CYCLE_OK=0
done
check "$CYCLE_OK" "1" "5 siklus ON->OFF konsisten"

echo
if [ "$FAIL" -eq 0 ]; then echo "RESULT: ALL PASS"; exit 0; fi
echo "RESULT: $FAIL FAIL"
exit 1
