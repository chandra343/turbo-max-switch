#!/bin/bash
# install.sh — pemasang Turbo MAX Switch untuk Linux (Arch, Debian, Ubuntu, Fedora, openSUSE, Alpine)
# Pakai: sudo ./install.sh [--no-deps]
set -euo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
SRC="$HERE/linux"
LIBDIR=/usr/local/lib/cpu-oc
BINDIR=/usr/local/bin
CONFDIR=/etc/cpu-oc
APPDIR=/usr/share/applications
ICONDIR=/usr/share/icons/hicolor/scalable/apps
NO_DEPS=0
[ "${1:-}" = "--no-deps" ] && NO_DEPS=1

say() { printf '\033[1;32m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[!]\033[0m %s\n' "$*"; }
die() { printf '\033[1;31m[x]\033[0m %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || die "jalankan sebagai root: sudo ./install.sh"

# ---- user yang akan diberi izin sudo tanpa password ---------------------
TARGET_USER="${SUDO_USER:-}"
if [ -z "$TARGET_USER" ] || [ "$TARGET_USER" = "root" ]; then
    TARGET_USER=$(logname 2>/dev/null || true)
fi
[ -n "$TARGET_USER" ] || die "tidak bisa menentukan user non-root; jalankan: sudo -u <user> ... atau set SUDO_USER"
id "$TARGET_USER" >/dev/null 2>&1 || die "user '$TARGET_USER' tidak ada"

# ---- deteksi package manager -------------------------------------------
PM=""
for c in pacman apt-get dnf zypper apk; do
    command -v "$c" >/dev/null 2>&1 && { PM=$c; break; }
done
say "distro package manager: ${PM:-tidak dikenal}"

install_deps() {
    [ "$NO_DEPS" -eq 1 ] && { warn "lewati instalasi dependensi (--no-deps)"; return 0; }
    case "$PM" in
        pacman)
            pacman -S --needed --noconfirm python python-gobject gtk3 msr-tools || warn "sebagian paket gagal dipasang"
            command -v intel-undervolt >/dev/null 2>&1 || \
                pacman -S --needed --noconfirm intel-undervolt 2>/dev/null || \
                warn "intel-undervolt tidak tersedia (undervolt akan dilewati; opsional)"
            ;;
        apt-get)
            apt-get update -qq || true
            apt-get install -y python3 python3-gi gir1.2-gtk-3.0 msr-tools || warn "sebagian paket gagal dipasang"
            warn "intel-undervolt tidak ada di repo Ubuntu/Debian resmi -> lompati undervolt (opsional)"
            ;;
        dnf)
            dnf install -y python3 python3-gobject gtk3 msr-tools || warn "sebagian paket gagal dipasang"
            ;;
        zypper)
            zypper --non-interactive install python3-gobject gtk3 msr-tools || warn "sebagian paket gagal dipasang"
            ;;
        apk)
            apk add python3 py3-gobject3 gtk+3.0 msr-tools || warn "sebagian paket gagal dipasang"
            ;;
        *)
            warn "package manager tidak dikenal; pastikan python3-gi + GTK3 + msr-tools terpasang manual"
            ;;
    esac
}

install_deps

# ---- cek dependensi runtime --------------------------------------------
if ! python3 -c "import gi; gi.require_version('Gtk','3.0'); from gi.repository import Gtk" >/dev/null 2>&1; then
    die "PyGObject/GTK3 belum tersedia. Pasang python3-gobject + gtk3 lalu ulangi, atau pakai CLI saja (cpu-oc)."
fi

# ---- salin berkas -------------------------------------------------------
say "memasang berkas ke sistem"
install -d -m 755 "$LIBDIR" "$CONFDIR"
install -m 755 "$SRC/oc-apply.sh" "$SRC/oc-revert.sh" "$LIBDIR/"
install -m 755 "$SRC/turbo-max-gui" "$BINDIR/turbo-max-gui"
install -m 755 "$SRC/cpu-oc" "$BINDIR/cpu-oc"
install -m 644 "$SRC/undervolt-on.conf" "$SRC/undervolt-off.conf" "$CONFDIR/"
install -d -m 755 "$APPDIR" "$ICONDIR"
install -m 644 "$SRC/cpu-oc.desktop" "$APPDIR/cpu-oc.desktop"
install -m 644 "$SRC/cpu-oc.svg" "$ICONDIR/cpu-oc.svg"

# ---- info hardware untuk GUI -------------------------------------------
RAM="?"
GPU="?"
if command -v dmidecode >/dev/null 2>&1; then
    RAM=$(dmidecode -t memory 2>/dev/null | awk -F": " '/Size: [0-9]/{s+=$2} /Configured Memory Speed/{sp=$2} END{if(s)printf "%d GB DDR%s", s, sp}' || echo "?")
fi
[ "$RAM" = "" ] && RAM="?"
for c in /sys/class/drm/card*/gt_max_freq_mhz; do
    [ -r "$c" ] && GPU=$(cat "$c") && break
done
{
    echo "RAM=${RAM:-?}"
    echo "GPU=${GPU:-?} MHz"
    echo "CPU=$(grep -m1 'model name' /proc/cpuinfo | cut -d: -f2- | sed 's/^ //')"
} > "$CONFDIR/hardware.txt"
chmod 644 "$CONFDIR/hardware.txt"

# ---- izin sudo tanpa password untuk dua skrip --------------------------
RULE=/etc/sudoers.d/50-cpu-oc
printf 'Cmnd_Alias TURBOMAX = %s/oc-apply.sh, %s/oc-revert.sh\n%s ALL=(root) NOPASSWD: TURBOMAX\n' \
    "$LIBDIR" "$LIBDIR" "$TARGET_USER" > "$RULE"
chmod 440 "$RULE"
if command -v visudo >/dev/null 2>&1; then
    visudo -c -f "$RULE" >/dev/null || die "aturan sudoers tidak valid"
fi

# ---- cache desktop/ikon -------------------------------------------------
command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "$APPDIR" >/dev/null 2>&1 || true
command -v gtk-update-icon-cache >/dev/null 2>&1 && gtk-update-icon-cache -f -t /usr/share/icons/hicolor >/dev/null 2>&1 || true

# ---- smoke test ---------------------------------------------------------
say "uji cepat"
sudo -u "$TARGET_USER" sudo -n "$LIBDIR/oc-revert.sh" >/dev/null 2>&1 || true
if "$BINDIR/cpu-oc" status >/dev/null 2>&1; then
    say "CLI cpu-oc siap"
else
    warn "cpu-oc status gagal; cek manual: $BINDIR/cpu-oc status"
fi

cat <<EOF

$(printf '\033[1;32mInstalasi selesai.\033[0m')

  GUI      : cari "Turbo MAX Switch" di launcher, atau jalankan turbo-max-gui
  CLI      : cpu-oc on | off | status
  Profil ON: CPU turbo+performance, RAM/THP tuned, SSD scheduler none+TRIM, NET fastopen
  Rollback : cpu-oc off   (nilai asli dipulihkan dari /var/lib/cpu-oc/snapshot.env)
  User     : $TARGET_USER (sudo tanpa password hanya untuk 2 skrip di $LIBDIR)

EOF
