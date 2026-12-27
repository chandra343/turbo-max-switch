# Turbo MAX Switch

One-click **ON/OFF** performance switch for the whole machine: CPU, RAM/VM, SSD, network —
with a snapshot of every original value so **OFF really means stock**.

Built for laptops where the vendor locks the multiplier (e.g. Intel U-series): it squeezes the
maximum the firmware allows, instead of pretending an overclock is possible.

```
                 ┌───────────────────────────┐
                 │   ⚡ TURBO MAX            │
                 │                           │
                 │        ┌────────┐         │
                 │        │   ON   │  ← 1 klik│
                 │        └────────┘         │
                 │  CPU  RAM  SSD  GPU  NET  │
                 └───────────────────────────┘
```

## Fitur per platform

| Lapisan | Linux (Arch / Ubuntu / Debian / Fedora / openSUSE / Alpine) | Windows 10/11 |
|---|---|---|
| CPU | governor `performance`, turbo on, plafon freq, C1-only, turbo-ratio MSR, **undervolt** (jika `intel-undervolt` terpasang) | power plan High/Ultimate, min/max processor state 100%, boost *Aggressive*, core parking 100%, active cooling |
| RAM/VM | THP `always`, swappiness 150, writeback 10/5, vfs_cache_pressure 50 | *large system cache* (`fsutil behavior memoryusage 2`) |
| SSD | I/O scheduler `none`, read-ahead 256 KB, `fstrim` + timer | disk never sleep, TRIM dipastikan aktif |
| GPU | dilaporkan live (plafon HW, i915) | dilaporkan live via counter |
| NET | `tcp_fastopen=3`, MTU probing, backlog 8192 (BBR/fq tetap) | TCP autotuning normal + RSS |
| Rollback | snapshot `/var/lib/cpu-oc/snapshot.env` → dipulihkan saat OFF | `%ProgramData%\TurboMax\snapshot.json` → dipulihkan saat OFF |

> **Jujur soal "overclock"**: pada CPU non-K/BGA (mis. i5-4310U) multiplier & BCLK terkunci.
> Turbo bawaan (3.0 GHz 1 thread / 2.6 GHz all-core) sudah plafon; yang bisa dinaikkan adalah
> *sustained* clock lewat power/thermal/undervolt. Windows tanpa driver pihak ketiga hanya bisa
> menyetel kebijakan daya resmi.

## Instalasi

### Linux — universal (Arch, Ubuntu, Debian, Fedora, openSUSE, Alpine)

```bash
git clone https://github.com/chandra343/turbo-max-switch.git
cd turbo-max-switch
sudo ./install.sh          # deteksi distro + pasang dependensi otomatis
# offline / dependensi sudah ada:
sudo ./install.sh --no-deps
```

Installer akan: memasang berkas, membuat aturan `sudoers` **hanya** untuk 2 skrip
(`NOPASSWD`, bukan `ALL`), menulis info hardware untuk GUI, dan memperbarui cache desktop.

### Arch Linux

```bash
cd linux/packaging/arch
makepkg -si
sudo /usr/share/turbo-max-switch/install.sh --no-deps   # aktifkan sudoers + info hardware
```

### Ubuntu / Debian (.deb)

```bash
cd linux/packaging/debian
./build-deb.sh
sudo apt install ../../dist/turbo-max-switch_1.0.2_*.deb
```

`postinst` menambahkan aturan sudoers untuk grup `sudo` (tetap hanya 2 skrip).
`intel-undervolt` tidak ada di repo resmi Ubuntu → lapisan undervolt otomatis dilewati.

### Windows 10/11

```powershell
git clone https://github.com/chandra343/turbo-max-switch.git
cd turbo-max-switch\windows
powershell -ExecutionPolicy Bypass -File .\Install.ps1          # + -Desktop untuk shortcut desktop
```

Buka **Turbo MAX Switch** dari Start Menu (UAC muncul sekali). Tanpa instalasi: jalankan
`TurboMax.cmd`. CLI: `powershell -File TurboMax.ps1 -Mode on|off|status`.

## Pemakaian

```bash
cpu-oc on        # profil maksimum
cpu-oc off       # kembali stok (snapshot dipulihkan)
cpu-oc status    # governor, clock, suhu, THP, scheduler, NET
```

GUI: cari **Turbo MAX Switch** di launcher (Linux) atau Start Menu (Windows).

**Shortcut keyboard (Hyprland)** — `SUPER + SHIFT + T` membuka / memfokuskan jendela
Turbo MAX Switch. Tambahkan ke `~/.config/hypr/hyprland.lua`:

```lua
hl.bind("SUPER + SHIFT + T", hl.dsp.exec_cmd("turbo-max-gui"))
```

lalu `hyprctl reload`. Karena `turbo-max-gui` memakai GTK single-instance, menekan
lagi shortcut saat jendela sudah terbuka hanya memfokuskan jendela yang ada
(tidak membuat jendela ganda).

## Keamanan

- Hak root dibatasi lewat `sudoers.d/50-cpu-oc` untuk dua skrip tetap — bukan `NOPASSWD: ALL`.
- `snapshot.env` / `snapshot.json` menyimpan nilai asli (`0600`) dan dipakai sebagai rollback.
- Semua perubahan bersifat runtime (sysfs/sysctl/powercfg) — reboot selalu mengembalikan keadaan aman.

## Uji

Lihat [`docs/TESTED.md`](docs/TESTED.md). Ringkas: Linux (Arch + Hyprland) diuji 5/5 siklus
ON↔OFF, klik GUI nyata, rollback presisi. Windows: diuji sintaks/struktur, jalan di PowerShell 5.1
(belum diuji pada mesin Windows fisik).

## Lisensi

MIT — lihat [LICENSE](LICENSE).
