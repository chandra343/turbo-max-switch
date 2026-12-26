Windows
=======
1. Klik kanan Install.ps1 -> Run with PowerShell (atau jalankan di PowerShell admin):
   powershell -ExecutionPolicy Bypass -File .\Install.ps1
2. Buka "Turbo MAX Switch" dari Start Menu.
3. CLI (PowerShell admin): powershell -File TurboMax.ps1 -Mode on|off|status

Tanpa instalasi: klik dua kali TurboMax.cmd.

Yang disetel saat ON:
  power plan High/Ultimate Performance, min/max processor state 100%,
  boost mode Aggressive, core parking 100%, active cooling,
  disk never sleep, large system cache, TRIM, TCP autotuning + RSS.
Nilai asli disimpan di %ProgramData%\TurboMax\snapshot.json dan dipulihkan saat OFF.

Catatan: Windows tidak mengizinkan overclock multiplier/undervolt MSR tanpa
driver pihak ketiga, jadi ini adalah performa maksimum lewat kebijakan resmi OS.
