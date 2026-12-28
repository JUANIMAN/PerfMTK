# Changelog

## v18.1

- **Optional PowerHook & ThermalHook Selector (Custom Mode)**: Choose whether to install HAL hooks (`VOL+` install / `VOL-` safe mode) during Custom Mode installation.
- **Safe Express Mode Android Gating**: Express Mode now enables HAL hooks automatically only on verified Android 14–16 (`SDK 34–36`), automatically skipping them on MIUI 14 / Android ≤ 13 (`SDK <= 33`) and Android 17+ (`SDK >= 37`) to prevent bootloops.
- **1-Boot Bootloop Self-Recovery Fuse**: `post-fs-data.sh` writes `.hook_boot_pending` before mounting the HAL overlay and `service.sh` clears it on `sys.boot_completed=1`; if a boot ever fails to complete, the next boot automatically creates `.disable_hal_hooks` and skips the overlay.
- **Dynamic `sepolicy.rule` Generation (Android 10 / Legacy Boot Fix)**: `sepolicy.rule` ships with base socket/SurfaceFlinger rules only (~1.3 KiB), and `customize.sh` appends rules only for the exact installed PowerHAL/ThermalHAL SELinux domains (`< 2.7 KiB` with hooks, `~1.3 KiB` without hooks), fixing the Android 10 (`begonia` / crDroid 6.27) boot regression caused by unused `mtk_hal_thermal` / `hal_thermal_mtk` rules pushing the file past 4 KiB.
- **Legacy MT6785 / Kernel 4.14 Telemetry Fix**: Normalized `helio-dvfsrc/dvfsrc_dump` `DDR` values (Hz/kHz/MHz, with 16-line scan limit) and added `g_cur_opp_freq` parsing for `/proc/gpufreq/gpufreq_var_dump` plus 64-bit safe devfreq/GED/gpufreqv2 parsing so legacy devices report accurate DRAM and GPU frequencies instead of raw kHz or `N/A`.
- **Manager Compatibility**: Fully compatible with `PerfMTK Manager v10.0.0` (no ABI changes).
