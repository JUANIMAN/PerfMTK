#!/system/bin/sh
MODDIR=${0%/*}

#################
# Initialization
#################

# Function to write to a file safely
write() {
  local file="$1"
  shift

  [ ! -e "$file" ] && return 1

  echo "$@" > "$file" 2>/dev/null && return 0

  local original_perms=$(stat -c '%a' "$file" 2>/dev/null)
  if [ -n "$original_perms" ]; then
    chmod u+rw "$file" 2>/dev/null
    echo "$@" > "$file" 2>/dev/null
    local result=$?
    chmod "$original_perms" "$file" 2>/dev/null
    return $result
  fi

  return 1
}

# Disable compaction proactiveness to eliminate background compaction stalls
write /proc/sys/vm/compaction_proactiveness 0

# Disable watermark boost to avoid unnecessary kswapd wakeups
write /proc/sys/vm/watermark_boost_factor 0

# Multi-Gen LRU (MGLRU)
write /sys/kernel/mm/lru_gen/enabled 0x0007

# zRAM tuning (page-cluster 0 for zero-latency single-page compressed swap and vma_ra_enabled true)
write /proc/sys/vm/page-cluster 0
write /proc/sys/vm/swappiness 100
write /sys/kernel/mm/swap/vma_ra_enabled true

# Preserved stock OEM PELT multiplier (HyperOS 2 defaults to 4, left untouched)
# write /proc/sys/kernel/sched_pelt_multiplier 4
write /proc/sys/kernel/sched_util_clamp_min_rt_default 0

# Low-latency default qdisc (network_driver captures stock tcp/socket sysctls before tuning)
write /proc/sys/net/core/default_qdisc fq_codel

# PerfMTK PowerHAL / ThermalHAL LD_PRELOAD overlay (with 1-boot self-recovery fuse)
if [ -f "$MODDIR/powerhook-setup.sh" ] && [ ! -f "$MODDIR/.disable_hal_hooks" ]; then
  if [ -f "$MODDIR/.hook_boot_pending" ]; then
    touch "$MODDIR/.disable_hal_hooks" 2>/dev/null || true
    rm -f "$MODDIR/.hook_boot_pending" 2>/dev/null || true
    log -t PerfMTK-PowerHook "Previous boot did not complete; auto-disabling HAL hooks for safe recovery" 2>/dev/null || true
  else
    touch "$MODDIR/.hook_boot_pending" 2>/dev/null || true
    sh "$MODDIR/powerhook-setup.sh" mount 2>/dev/null || true
  fi
fi
