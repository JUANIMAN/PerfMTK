#!/system/bin/sh

# Terminate running PerfMTK Daemon cleanly before SIGKILL fallback
if pidof perfmtkd >/dev/null 2>&1; then
  killall perfmtkd 2>/dev/null
  waited=0
  while pidof perfmtkd >/dev/null 2>&1 && [ "$waited" -lt 20 ]; do
    sleep 0.1
    waited=$((waited + 1))
  done
  if pidof perfmtkd >/dev/null 2>&1; then
    pkill -9 perfmtkd 2>/dev/null
  fi
fi

# Clean up symlinks in root PATH
rm -f /data/adb/ksu/bin/perfmtk /data/adb/ksu/bin/thermal_limit 2>/dev/null
rm -f /data/adb/ap/bin/perfmtk /data/adb/ap/bin/thermal_limit 2>/dev/null
rm -f /data/adb/magisk/perfmtk /data/adb/magisk/thermal_limit 2>/dev/null

# Clean up legacy configs / transient files
rm -f /data/local/app_profiles.conf 2>/dev/null
rm -f /data/local/tmp/perfmtk* 2>/dev/null
rm -f /dev/socket/perfmtkd.sock 2>/dev/null

# Reset properties
resetprop --delete sys.perfmtk.current_profile 2>/dev/null
resetprop --delete sys.perfmtk.thermal_state 2>/dev/null
resetprop --delete sys.perfmtk.display_fps 2>/dev/null
for prop in \
  persist.sys.mms.use_integrated_memory_reclaim \
  persist.sys.imr.memfree.limit \
  persist.sys.mmms.switch \
  persist.sys.mmms.cwpm.enable; do
  resetprop -p -d "$prop" 2>/dev/null || true
done

# Restore/clean dynamic lmkd_native overrides before removing backup dir
LMKD_SNAP="/data/adb/perfmtk_backup/lmkd_orig.conf"
if [ -f "$LMKD_SNAP" ]; then
  while IFS='=' read -r k v; do
    case "$k" in
      '' | \#*) continue ;;
      persist.device_config.lmkd_native.*)
        if [ "$v" = "__UNSET__" ] || [ -z "$v" ]; then
          resetprop -p -d "$k" 2>/dev/null || true
        else
          setprop "$k" "$v" 2>/dev/null || true
        fi
        ;;
    esac
  done < "$LMKD_SNAP"
else
  for prop in \
    persist.device_config.lmkd_native.swap_compression_ratio \
    persist.device_config.lmkd_native.swap_free_low_percentage \
    persist.device_config.lmkd_native.psi_partial_stall_ms \
    persist.device_config.lmkd_native.psi_complete_stall_ms \
    persist.device_config.lmkd_native.thrashing_limit \
    persist.device_config.lmkd_native.lowmem_min_oom_score; do
    resetprop -p -d "$prop" 2>/dev/null || true
  done
fi
setprop lmkd.reinit 1 2>/dev/null || true

# Restore persistent per-game am compat downscale overrides
DOWNSCALE_SNAP="/data/adb/perfmtk_backup/downscale_orig.conf"
if [ -f "$DOWNSCALE_SNAP" ]; then
  DOWNSCALE_TMP="/dev/.perfmtk_downscale_cleanup.conf"
  cp "$DOWNSCALE_SNAP" "$DOWNSCALE_TMP" 2>/dev/null
  (
    waited=0
    while [ "$(getprop sys.boot_completed 2>/dev/null)" != "1" ] && [ "$waited" -lt 60 ]; do
      sleep 1
      waited=$((waited + 1))
    done
    while IFS='|' read -r pkg pct || [ -n "$pkg" ]; do
      case "$pkg" in '' | \#*) continue ;; esac
      [ -n "$pct" ] || continue
      am compat reset DOWNSCALED "$pkg" 2>/dev/null || true
      am compat reset "DOWNSCALE_${pct}" "$pkg" 2>/dev/null || true
    done < "$DOWNSCALE_TMP"
    rm -f "$DOWNSCALE_TMP" 2>/dev/null
  ) >/dev/null 2>&1 &
fi

rm -rf /data/adb/perfmtk_backup 2>/dev/null

# Clean up PerfMTK PowerHAL overlay and shared gate
if grep -q " /vendor/bin/hw overlay .*lowerdir=/dev/.perfmtk_pwr/hw:" /proc/mounts 2>/dev/null; then
  umount /vendor/bin/hw 2>/dev/null || umount -l /vendor/bin/hw 2>/dev/null || true
fi
rm -f /data/vendor/powerhal/.perfmtk_gate /data/vendor/thermal/.perfmtk_thermal_gate
rm -rf /dev/.perfmtk_pwr
