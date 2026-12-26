#!/bin/bash
# oc-revert.sh — restore stock/balanced behaviour (CPU + RAM + SSD + NET)
set -u

PSTATE=/sys/devices/system/cpu/intel_pstate
STATE=/run/cpu-oc.state
SNAPDIR=/var/lib/cpu-oc
SNAP=$SNAPDIR/snapshot.env
UV_OFF=/etc/cpu-oc/undervolt-off.conf
UV_TARGET=/etc/intel-undervolt.conf

log() { printf '%s\n' "$*"; }
[ "$(id -u)" -eq 0 ] || { log "ERROR: root required"; exit 1; }

pick_gov() {
    local want=$1 avail
    avail=$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_available_governors 2>/dev/null || echo "")
    case " $avail " in *" $want "*) echo "$want"; return ;; esac
    for g in schedutil ondemand powersave; do
        case " $avail " in *" $g "*) echo "$g"; return ;; esac
    done
    echo ""
}

# ---------- CPU ----------
if [ -d "$PSTATE" ]; then
    [ -w "$PSTATE/no_turbo" ]     && echo 0   > "$PSTATE/no_turbo"     || true
    [ -w "$PSTATE/max_perf_pct" ] && echo 100 > "$PSTATE/max_perf_pct" || true
    [ -w "$PSTATE/min_perf_pct" ] && echo 26  > "$PSTATE/min_perf_pct" || true
fi
GOV=$(pick_gov schedutil)
[ -n "$GOV" ] && for g in /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor; do
    [ -w "$g" ] && echo "$GOV" > "$g" || true
done
for d in /sys/devices/system/cpu/cpu*/cpuidle/state*/disable; do
    [ -w "$d" ] && echo 0 > "$d" 2>/dev/null || true
done
if [ -r "$UV_OFF" ] && command -v intel-undervolt >/dev/null 2>&1; then
    install -m 644 "$UV_OFF" "$UV_TARGET"
    intel-undervolt apply >/dev/null 2>&1 || true
fi

# ---------- restore snapshot (or distro defaults when missing) ----------
if [ -f "$SNAP" ]; then
    # shellcheck disable=SC1090
    . "$SNAP"
    for k in swappiness dirty_ratio dirty_background_ratio dirty_expire_centisecs \
             dirty_writeback_centisecs vfs_cache_pressure; do
        var="SYS_vm_$k"
        val=$(eval "printf '%s' \"\${$var:-}\"")
        [ -n "$val" ] && sysctl -qw "vm.$k=$val" || true
    done
    for k in tcp_fastopen tcp_mtu_probing; do
        var="SYS_net_ipv4_$k"
        val=$(eval "printf '%s' \"\${$var:-}\"")
        [ -n "$val" ] && sysctl -qw "net.ipv4.$k=$val" || true
    done
    var=SYS_net_core_netdev_max_backlog
    val=$(eval "printf '%s' \"\${$var:-}\"")
    [ -n "$val" ] && sysctl -qw "net.core.netdev_max_backlog=$val" || true

    [ -n "${THP:-}" ]    && echo "$THP"    > /sys/kernel/mm/transparent_hugepage/enabled 2>/dev/null || true
    [ -n "${THPDEF:-}" ] && echo "$THPDEF" > /sys/kernel/mm/transparent_hugepage/defrag  2>/dev/null || true

    for d in /sys/block/sd* /sys/block/nvme*n1; do
        [ -e "$d/queue/scheduler" ] || continue
        n=$(basename "$d")
        var="SCHED_$n"; val=$(eval "printf '%s' \"\${$var:-}\"")
        [ -n "$val" ] && echo "$val" > "$d/queue/scheduler" 2>/dev/null || true
        var="RA_$n"; val=$(eval "printf '%s' \"\${$var:-}\"")
        [ -n "$val" ] && echo "$val" > "$d/queue/read_ahead_kb" 2>/dev/null || true
    done
else
    # no snapshot (e.g. after reboot): fall back to distro defaults
    sysctl --system >/dev/null 2>&1 || true
    echo madvise      > /sys/kernel/mm/transparent_hugepage/enabled 2>/dev/null || true
    echo madvise      > /sys/kernel/mm/transparent_hugepage/defrag  2>/dev/null || true
    for d in /sys/block/sd* /sys/block/nvme*n1; do
        [ -e "$d/queue/scheduler" ] || continue
        echo mq-deadline > "$d/queue/scheduler" 2>/dev/null || true
        echo 128 > "$d/queue/read_ahead_kb" 2>/dev/null || true
    done
fi

rm -f "$SNAP"
printf 'off\n' > "$STATE"; chmod 644 "$STATE" 2>/dev/null || true

log "PROFILE: OFF (stock/balanced, governor=$GOV)"
log "thp=$(sed -n 's/.*\[\(.*\)\].*/\1/p' /sys/kernel/mm/transparent_hugepage/enabled 2>/dev/null) swappiness=$(sysctl -n vm.swappiness) fastopen=$(sysctl -n net.ipv4.tcp_fastopen)"
exit 0
