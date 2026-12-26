# Test matrix

Mesin uji: Dell laptop, Intel Core i5-4310U (2C/4T, 12 GB DDR3-1600, SanDisk SD7SB3Q-128G SATA SSD),
Arch Linux rolling, kernel dengan `intel_pstate` (passive) + `intel_cpufreq`, desktop Hyprland (Wayland).

## Linux — teruji langsung

| Uji | Hasil | Bukti |
|---|---|---|
| Siklus ON↔OFF 5× berturut (installer repo) | 5/5 sukses | `apply=0[thp=always sw=150 sda=none ra=256]` · `revert=0[thp=madvise sw=100 sda=kyber ra=128]` |
| Klik tombol GUI (X11 + xdotool, harness Xvfb) | berubah nyata | klik1 → OFF (madvise/100/kyber), klik2 → ON (always/150/none) |
| GUI Wayland (Hyprland) | tampil & live update 1 dtk | `hyprctl clients` → window `turbo-max-gui` 450×640 |
| CLI | OK | `cpu-oc status` → governor/clock/suhu/THP/scheduler/NET |
| Rollback snapshot | presisi | nilai asli dipulihkan persis; snapshot dihapus |
| Undervolt | −59,57 mV CPU/Cache, −49,80 mV GPU | `intel-undervolt read` |
| Turbo ratio MSR | 0x1AD = 0x1e1e1e1e (30×) | `rdmsr` |

Batas hardware yang tercatat: 3.0 GHz 1 thread, 2.6 GHz all-core (power/thermal cap firmware),
PL1/PL2 30 W terkunci BIOS (MSR 0x610 bit63 = lock), iGPU 1100 MHz (RP0).

## Bukti otomatis (dapat dijalankan sendiri)

| Perintah | Hasil |
|---|---|
| `sudo ./docs/tests/linux-verify.sh` | **17/17 PASS**, termasuk restore identik baseline pada 16 parameter |
| `pwsh -File docs/tests/windows-logic-test.ps1` | **26/26 PASS** (powercfg/fsutil/netsh tiruan, snapshot & rollback diperiksa) |
| `linux/packaging/debian/build-deb.sh` | .deb 8,8 KB terbentuk, `dpkg-deb -I` + `-c` sesuai |
| `makepkg -f` (PKGBUILD) | paket `turbo-max-switch-1.0.0-1-any.pkg.tar.zst` (29 KB) berhasil dibangun |

## Distribusi lain

| Target | Status |
|---|---|
| Ubuntu/Debian (`apt`, `python3-gi`, deb) | `.deb` **berhasil dibangun** & isinya diverifikasi; `postinst` dipetakan; instalasi nyata di Ubuntu belum dijalankan (tidak ada mesin Debian di sini) |
| Fedora (`dnf`) / openSUSE (`zypper`) / Alpine (`apk`) | pemetaan paket disiapkan; belum dieksekusi |
| Arch | `install.sh` **dijalankan langsung** (exit 0) + 5/5 siklus; `makepkg -f` **berhasil** membangun paket dari tag rilis |
| Windows 10/11 | `TurboMax.ps1` (WinForms + powercfg/fsutil/netsh) + Install/Uninstall + CLI `-Mode`; **sintaks lolos parser PowerShell 7.7.1 (`Parser::ParseFile`, 3/3 OK)**; belum dijalankan di Windows fisik (tidak ada mesin Windows di sini) |

Catatan: pada distro non-Arch, `intel-undervolt` tidak tersedia di repo resmi → lapisan
undervolt dilewati otomatis (`command -v intel-undervolt` guard), sisa fitur tetap berjalan.
