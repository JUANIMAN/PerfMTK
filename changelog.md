# Changelog

## v18.3

- **Per-Profile `GED_KPI_ENABLE` Control**: Added `GED_KPI_ENABLE` (`-1` Auto/Stock default, `0` Off, `1` On) with stock capture, drift reinforcement, clean restore on reset, and `features.ged_kpi` capability reporting.
- **Per-Game Resolution Downscaling (Android 12+)**: Added `downscale=0.30..0.90` (step `0.05`) using the native `am compat` backend (avoids OEM Game Turbo cropping), atomic ledger (`/data/adb/perfmtk_backup/downscale_orig.conf`), `perfmtk --reset-downscale` / IPC cleanup, `features.game_downscale` capability reporting, and automatic restoration on uninstall.
- **Render Booster & Adaptive Budget Fixes**: Added periodic in-memory thread clone re-auditing for late-spawned render threads, removed the `reinforce_policy_max_freqs` conflict in `performance`, switched `adaptive_budget` to read `/sys/kernel/thermal/is_cpu_limit` directly (multi-SoC 2/3-cluster safe), normalized kHz/Hz GPU OPP units for non-devfreq SoCs, ensured clean `adaptive_budget` / `cpu_driver` state resets across profile switches, and added an O(1) idle fast-path.
- **HAL Hooks, Security & Engine Hardening**: Tightened PowerHAL/ThermalHAL cmdline matching to reject stub/example binaries, reduced `libperfmtk_powerhook.so` RSS (`-256 KB`) with lock-free atomic seqlock reads and cached `libperfmtk_thermalhook.so` prefix fast-path, locked `@perfmtkd_ctrl` mutations to `root` + `PerfMTK Manager`, unified the cached `fpsgo_status` reader, and resolved thread-safety/concurrency issues across drivers.
- **Companion Compatibility**: Designed for `PerfMTK Manager v10.1.0` and `PerfMTK-Hook v6.4`.
