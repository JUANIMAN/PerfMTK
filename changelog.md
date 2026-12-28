# Changelog

## v18.2

- **MediaTek GPU Compatibility Overhaul**:
  - Fixed `loading_base_dvfs_step` ratchet bug: removed the `= 4` (`0x0004`) default that zeroed `ultra_low_step_size` and locked GPUs at max OPP in `balanced` / `powersave` / `powersave+` on non-CSF Mali GPUs. Explicit overrides now capture stock in **hex base 16**, preserve the high byte, write uncached, and restore on reset.
  - Added multi-generation working GPU OPP probing (`stack_working_opp_table` → `gpu_working_opp_table` → `gpufreq_opp_dump` → `devfreq`), descending sort/deduplication, and `gpu_type = "devfreq"` detection when `/proc/gpufreq*` is absent — populating all OPPs on devices without devfreq.
  - Fixed `/proc/gpufreqv2/limit_table` verb (`"ignore"` → `"switch"`), stopped blind lossy `timer_base_dvfs_margin = 798/0` writes, preserved stock `is_GED_KPI_enabled` in `powersave`/`powersave+`, gated `dvfs_loading_mode` to Mali CSF (`mcu_shader_pwroff_timeout_ns`), captured/restored `dcs_mode`, kept `GPU_GOVERNOR="dummy"` on proxy devfreq, and updated `gpu_op_probe()` to accept `gpufreqv2`/`gpufreq` without devfreq.
  - Updated `gpufreq_status` fallback telemetry to prioritize `[STACK OPP]`/`[STACK-OPP]` and support Linux `6.12` `[GPU-OPP]`.
  - Added legacy Linux `3.18`–`4.14` fallbacks: shared GED HAL path resolver (`/sys/kernel/ged/hal` → `/sys/kernel/debug/ged/hal` → `/d/ged/hal`), `/proc/gpufreq/gpufreq_limited_thermal_ignore` (without touching PMIC `*_oc_ignore` / `*_low_batt_*` fuses), tabular `helio-dvfsrc/dvfsrc_opp_table` parsing (`[OPPxx]: ... <khz> khz`) for DRAM bounds and OPP release count, and debugfs/procfs `fpsgo_status` fallback in `render_booster`.
  - **Note for upgrading users on devices with empty GPU bounds**: run `su -c "perfmtk --reprobe"` (or reinstall the module) so `device.conf` picks up the working OPP table.
- **Manager Compatibility**: Fully compatible with `PerfMTK Manager v10.0.1` (no ABI changes).
