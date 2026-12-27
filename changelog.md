# Changelog

## v18.0

- **Thermal Authority & ThermalHook Overlay**: Real-time ThermalHAL interception, `sports_mode=0` MCUPM silicon-cap unlock, PCB-NTC skin compensation with 2-sample emergency hysteresis, and automatic `battery/charge_control_limit` reset to `0` when stopping OEM thermal services (also on `THERMAL_EMERGENCY` exit).
- **Render Booster v3.1 & Isolated Audio Plane**: Streamlined 3-plane architecture with `RbLedger` exact restore, O(Δ) thread discovery, `500 ms` clone micro-burst, FPSGO zombie-clamp rescue, dedicated Big-core Audio Plane (`0` underruns), `system-background` HWC protection, and `kswapd0` unpinning for UE5 games.
- **AdaptiveBudgetCtrl**: Dynamic thermal/GPU/FPSGO budget controller with tabular `fpsgo_status` parsing, Vulkan UE5 safety guard, and zero ping-pong reinforcement across CPU/GPU drivers.
- **Dynamic LMKD & MGLRU Memory Engine**: Capability-driven `lmkd` ratio calibration from live `zram0/mm_stat`, atomic snapshot/restore with `oom_kill` + PSI auto-rollback watchdog and 30-min clean cooldown auto-rearm (3/boot cap), anti-refault `<= 8 GB` presets (`60/30/1000/60`), and `smaps`-sorted background pageout.
- **Network Latency Driver**: Reversible `bbr` + `fq_codel`, multi-NIC `operstate` RPS/RFS steering, and Wi-Fi low-latency mode.
- **Smart Charge, PD/PPS Bypass & v17.3 Upgrade Hardening**: Idempotent `SMART_CHG_NAVIGATION` / `hq_chg` NVDC bypass, `7 s` post-plug-in PD/PPS leak detection with two-phase edge re-trigger (compatible with `batterysecret` VDM authentication), `s_stock_*` anti-poisoning across restarts/`perfmtk -d`, `smart_chg` auto-detection with opt-in `Performance` bypass defaults, `store_mode` rejection, and automatic legacy `v17.3` config migration in `customize.sh`.
- **16 KB Page-Size & Daemon Efficiency**: Dynamic `_SC_PAGESIZE` SHM support, mmap seqlock PowerHook/ThermalHook gates with O(1) HAL liveness checks, and ~31% lower daemon CPU overhead.

### Notes

Upgrade installs automatically migrate legacy `v17.3` `store_mode`, dual-enabled bypass/turbo flags, and `<= 8 GB` presets.
