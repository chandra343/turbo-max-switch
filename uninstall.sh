#!/bin/bash
# uninstall.sh — hapus Turbo MAX Switch dari sistem
set -euo pipefail
[ "$(id -u)" -eq 0 ] || { echo "jalankan sebagai root: sudo ./uninstall.sh" >&2; exit 1; }

LIBDIR=/usr/local/lib/cpu-oc
echo "==> melepas profil (kembali ke stok)"
/usr/local/bin/cpu-oc off >/dev/null 2>&1 || true

echo "==> menghapus berkas"
rm -f "$LIBDIR/oc-apply.sh" "$LIBDIR/oc-revert.sh"
rmdir "$LIBDIR" 2>/dev/null || true
rm -f /usr/local/bin/turbo-max-gui /usr/local/bin/cpu-oc
rm -f /usr/share/applications/cpu-oc.desktop
rm -f /usr/share/icons/hicolor/scalable/apps/cpu-oc.svg
rm -f /etc/sudoers.d/50-cpu-oc
rm -rf /var/lib/cpu-oc
rm -rf /etc/cpu-oc
rm -f /run/cpu-oc.state

command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database /usr/share/applications >/dev/null 2>&1 || true
command -v gtk-update-icon-cache >/dev/null 2>&1 && gtk-update-icon-cache -f -t /usr/share/icons/hicolor >/dev/null 2>&1 || true
echo "==> selesai. Paket dependensi (python3-gi, gtk3, msr-tools) dibiarkan terpasang."
