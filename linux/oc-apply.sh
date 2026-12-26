#!/bin/bash
# oc-apply.sh — "TURBO MAX" profile: CPU + RAM/VM + SSD + NET
# Portable: works on Arch/Debian/Ubuntu/Fedora etc. (intel_pstate or acpi-cpufreq)
# Original values are snapshotted once to /var/lib/cpu-oc/snapshot.env for rollback.
set -u

PSTATE=/sys/devices/system/cpu/intel_pstate
STATE=/run/cpu-oc.state
SNAPDIR=/var/lib/cpu-oc
SNAP=$SNAPDIR/snapshot.env
UV_ON=/etc/cpu-oc/undervolt-on.conf
UV_TARGET=/etc/intel-undervolt.conf

log() { printf '%s\n' "$*"; }
[ "$(id -u)" -eq 0 ] || { log "ERROR: root required"; exit 1; }

# ---- pick a useful governor that actually exists on this machine --------
pick_gov() {
    local want=$1 avail
    avail=$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_available_governors 2>/dev/null || echo "")
    case " $avail " in
        *" $want "*) echo "$want"; return ;;
    esac
    for g in performance schedutil ondemand; do
        case " $avail " in *" $g "*) echo "$g"; return ;; esac
    done
    echo ""
}

# ---------- snapshot original values (once) ----------
mkdir -p "$SNAPDIR"
if [ ! -f "$SNAP" ]; then
    {
        for k in vm.swappiness vm.dirty_ratio vm.dirty_background_ratio \
                 vm.dirty_expire_centisecs vm.dirty_writeback_centisecs \
                 vm.vfs_cache_pressure net.ipv4.tcp_fastopen \
                 net.ipv4.tcp_mtu_probing net.core.netdev_max_backlog; do
            echo "SYS_$(printf '%s' "$k" | tr '.' '_')=$(sysctl -n "$k" 2>/dev/null || echo "")"
        done
        echo "THP=$(sed -n 's/.*\[\(.*\)\].*/\1/p' /sys/kernel/mm/transparent_hugepage/enabled 2>/dev/null)"
        echo "THPDEF=$(sed -n 's/.*\[\(.*\)\].*/\1/p' /sys/kernel/mm/transparent_hugepage/defrag 2>/dev/null)"
        for d in /sys/block/sd* /sys/block/nvme*n1; do
            [ -e "$d/queue/scheduler" ] || continue
            n=$(basename "$d")
            echo "SCHED_$n=$(sed -n 's/.*\[\(.*\)\].*/\1/p' "$d/queue/scheduler")"
            echo "RA_$n=$(cat "$d/queue/read_ahead_kb" 2>/dev/null)"
        done
    } > "$SNAP"
    chmod 600 "$SNAP"
fi

# ---------- CPU ----------
if [ -d "$PSTATE" ]; then
    [ -w "$PSTATE/no_turbo" ]     && echo 0   > "$PSTATE/no_turbo"     || true
    [ -w "$PSTATE/max_perf_pct" ] && echo 100 > "$PSTATE/max_perf_pct" || true
    [ -w "$PSTATE/min_perf_pct" ] && echo 50  > "$PSTATE/min_perf_pct" || true
fi
GOV=$(pick_gov performance)
[ -n "$GOV" ] && for g in /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor; do
    [ -w "$g" ] && echo "$GOV" > "$g" || true
done
for c in /sys/devices/system/cpu/cpu*/cpufreq; do
    [ -w "$c/scaling_max_freq" ] && [ -r "$c/cpuinfo_max_freq" ] && \
        cat "$c/cpuinfo_max_freq" > "$c/scaling_max_freq" 2>/dev/null || true
done
for e in /sys/devices/system/cpu/cpu*/cpufreq/energy_performance_preference; do
    [ -w "$e" ] && echo performance > "$e" 2>/dev/null || true
done
for d in /sys/devices/system/cpu/cpu*/cpuidle/state*/disable; do
    [ -e "$d" ] || continue
    idx=$(printf '%s' "$d" | sed -E 's|.*/state([0-9]+)/disable|\1|')
    [ "$idx" -ge 1 ] && [ -w "$d" ] && echo 1 > "$d" 2>/dev/null || true
done
# turbo ratio limit back to fused max (Intel Haswell+ MSR 0x1AD)
modprobe msr 2>/dev/null || true
if command -v wrmsr >/dev/null 2>&1; then
    for p in $(seq 0 $(( $(nproc) - 1 ))); do
        wrmsr -p"$p" 0x1ad 0x1e1e1e1e 2>/dev/null || true
    done
fi
# undervolt (optional: only if intel-undervolt is installed)
if [ -r "$UV_ON" ] && command -v intel-undervolt >/dev/null 2>&1; then
    install -m 644 "$UV_ON" "$UV_TARGET"
    intel-undervolt apply >/dev/null 2>&1 || true
fi

# ---------- RAM / VM ----------
sysctl -qw vm.swappiness=150
sysctl -qw vm.dirty_ratio=10
sysctl -qw vm.dirty_background_ratio=5
sysctl -qw vm.dirty_expire_centisecs=3000
sysctl -qw vm.dirty_writeback_centisecs=1500
sysctl -qw vm.vfs_cache_pressure=50
echo always > /sys/kernel/mm/transparent_hugepage/enabled 2>/dev/null || true
echo defer  > /sys/kernel/mm/transparent_hugepage/defrag  2>/dev/null || true

# ---------- SSD / I/O ----------
for d in /sys/block/sd* /sys/block/nvme*n1; do
    [ -e "$d/queue/scheduler" ] || continue
    echo none > "$d/queue/scheduler" 2>/dev/null || true
    echo 256  > "$d/queue/read_ahead_kb" 2>/dev/null || true
done
command -v fstrim >/dev/null 2>&1 && timeout 90 fstrim -av >/dev/null 2>&1 || true

# ---------- NET ----------
sysctl -qw net.ipv4.tcp_fastopen=3
sysctl -qw net.ipv4.tcp_mtu_probing=1
sysctl -qw net.core.netdev_max_backlog=8192

printf 'on\n' > "$STATE"; chmod 644 "$STATE" 2>/dev/null || true

# ---------- report ----------
log "PROFILE: TURBO MAX (CPU+RAM+SSD+NET)"
log "governor=$GOV thp=$(sed -n 's/.*\[\(.*\)\].*/\1/p' /sys/kernel/mm/transparent_hugepage/enabled 2>/dev/null) swappiness=$(sysctl -n vm.swappiness)"
for d in /sys/block/sd* /sys/block/nvme*n1; do
    [ -e "$d/queue/scheduler" ] || continue
    log "$(basename "$d") sched=$(sed -n 's/.*\[\(.*\)\].*/\1/p' "$d/queue/scheduler") ra=$(cat "$d/queue/read_ahead_kb")"
done
log "net=$(sysctl -n net.ipv4.tcp_congestion_control) fastopen=$(sysctl -n net.ipv4.tcp_fastopen)"
exit 0
