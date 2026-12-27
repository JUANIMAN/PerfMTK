# Changelog

## v18.1

- **Optional PowerHook & ThermalHook Selector (Custom Mode)**: Choose whether to install HAL hooks (`VOL+` install / `VOL-` safe mode) during Custom Mode installation.
- **Safe Express Mode Android Gating**: Express Mode now enables HAL hooks automatically only on verified Android 14–16 (`SDK 34–36`), automatically skipping them on MIUI 14 / Android ≤ 13 (`SDK <= 33`) and Android 17+ (`SDK >= 37`) to prevent bootloops.
- **1-Boot Bootloop Self-Recovery Fuse**: `post-fs-data.sh` writes `.hook_boot_pending` before mounting the HAL overlay and `service.sh` clears it on `sys.boot_completed=1`; if a boot ever fails to complete, the next boot automatically creates `.disable_hal_hooks` and skips the overlay.
- **Legacy MediaTek HIDL ThermalHAL SELinux Rules**: Added missing `mtk_hal_thermal` / `hal_thermal_mtk` rules in `sepolicy.rule` for Android 12–13 devices that opt in to HAL hooks.
- **Manager Compatibility**: Fully compatible with `PerfMTK Manager v10.0.0` (no ABI changes).
