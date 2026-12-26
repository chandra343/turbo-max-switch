#!/bin/bash
# build-deb.sh — bikin paket .deb untuk Debian/Ubuntu (jalankan di mesin Debian/Ubuntu)
set -euo pipefail
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ROOT=$(cd "$HERE/../../.." && pwd)
VER=1.0.1
ARCH=$(dpkg --print-architecture 2>/dev/null || echo amd64)
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT

mkdir -p "$STAGE/DEBIAN" "$STAGE/usr/lib/cpu-oc" "$STAGE/usr/bin" "$STAGE/etc/cpu-oc" \
         "$STAGE/usr/share/applications" "$STAGE/usr/share/icons/hicolor/scalable/apps"
install -m755 "$ROOT/linux/oc-apply.sh" "$ROOT/linux/oc-revert.sh" "$STAGE/usr/lib/cpu-oc/"
install -m755 "$ROOT/linux/turbo-max-gui" "$ROOT/linux/cpu-oc" "$STAGE/usr/bin/"
install -m644 "$ROOT/linux/undervolt-on.conf" "$ROOT/linux/undervolt-off.conf" "$STAGE/etc/cpu-oc/"
install -m644 "$ROOT/linux/cpu-oc.desktop" "$STAGE/usr/share/applications/"
install -m644 "$ROOT/linux/cpu-oc.svg" "$STAGE/usr/share/icons/hicolor/scalable/apps/"

cat > "$STAGE/DEBIAN/control" <<CTL
Package: turbo-max-switch
Version: $VER
Section: admin
Priority: optional
Architecture: $ARCH
Depends: python3, python3-gi, gir1.2-gtk-3.0
Recommends: msr-tools
Maintainer: chandra343 <https://github.com/chandra343>
Description: One-click maximum-performance toggle (CPU/RAM/SSD/NET)
 Sets CPU governor/turbo, VM/THP tuning, SSD scheduler and network options
 with a single ON/OFF switch, and restores original values on OFF.
CTL

cat > "$STAGE/DEBIAN/postinst" <<'PI'
#!/bin/sh
set -e
printf '%s\n' 'Cmnd_Alias TURBOMAX = /usr/lib/cpu-oc/oc-apply.sh, /usr/lib/cpu-oc/oc-revert.sh' \
              '%sudo ALL=(root) NOPASSWD: TURBOMAX' > /etc/sudoers.d/50-cpu-oc
chmod 440 /etc/sudoers.d/50-cpu-oc
[ -x /usr/sbin/visudo ] && visudo -c -f /etc/sudoers.d/50-cpu-oc >/dev/null || true
update-desktop-database /usr/share/applications >/dev/null 2>&1 || true
gtk-update-icon-cache -f -t /usr/share/icons/hicolor >/dev/null 2>&1 || true
PI
chmod 755 "$STAGE/DEBIAN/postinst"

cat > "$STAGE/DEBIAN/prerm" <<'PR'
#!/bin/sh
set -e
[ -x /usr/bin/cpu-oc ] && /usr/bin/cpu-oc off >/dev/null 2>&1 || true
PR
chmod 755 "$STAGE/DEBIAN/prerm"

OUT="$ROOT/dist"
mkdir -p "$OUT"
dpkg-deb --root-owner-group -Zxz --build "$STAGE" "$OUT/turbo-max-switch_${VER}_${ARCH}.deb"
echo "paket dibuat: $OUT/turbo-max-switch_${VER}_${ARCH}.deb"
