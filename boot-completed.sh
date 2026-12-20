#!/system/bin/sh

STATE=/data/adb/aod-port-watchdog
MODDIR=/data/adb/modules/aod-port
PROVIDER=content://com.samsung.android.app.aodservice.provider/settings

mkdir -p "$STATE"
printf '0\n' > "$STATE/fail_count"
date > "$STATE/boot_ok"

wait_for_core_services() {
  count=0
  while [ "$count" -lt 120 ]; do
    if /system/bin/service check settings 2>/dev/null | grep -q 'found' &&
       /system/bin/service check activity 2>/dev/null | grep -q 'found'; then
      return 0
    fi
    sleep 1
    count=$((count + 1))
  done
  return 1
}

wait_for_aod_provider() {
  count=0
  while [ "$count" -lt 90 ]; do
    if /system/bin/timeout 5 /system/bin/content query \
      --uri "$PROVIDER/aod_star_main" 2>/dev/null | grep -q 'aod_star_main='; then
      return 0
    fi
    sleep 1
    count=$((count + 1))
  done
  return 1
}

apply_aod_settings() {
  /system/bin/settings put system aod_mode 1
  /system/bin/settings put secure doze_always_on 1
  /system/bin/settings put system aod_charging_mode 1
  /system/bin/settings put system aod_tap_to_show_mode 0
  /system/bin/settings put system aod_display_mode_auto 0
}

if /system/bin/pm path com.samsung.android.app.aodservice 2>/dev/null | grep -q '^package:' &&
   wait_for_core_services; then
  apply_aod_settings

  if wait_for_aod_provider; then
    /system/bin/content update --uri "$PROVIDER/aod_star_main" --bind aod_star_main:i:1
    /system/bin/content update --uri "$PROVIDER/aod_star_clock" --bind aod_star_clock:i:1
    # AOD may reset some system keys while its provider starts.
    apply_aod_settings
    echo "AOD package and provider ready; always-on AOD applied at $(date)" > "$STATE/status"
  else
    echo "AOD package visible but provider was not ready at $(date)" > "$STATE/status"
  fi
else
  echo "AOD package or core Android services were not ready at $(date)" > "$STATE/status"
fi

{
  echo "time=$(date)"
  echo "boot_completed=$(getprop sys.boot_completed)"
  echo "module_disable=$([ -f "$MODDIR/disable" ] && echo yes || echo no)"
  echo "package_path=$(/system/bin/pm path com.samsung.android.app.aodservice 2>&1)"
  echo "aod_feature=$(/system/bin/pm list features 2>/dev/null | grep -x 'feature:com.samsung.feature.aodservice_v10' || true)"
  echo "aod_settings=$(/system/bin/cmd package resolve-activity --brief -a com.samsung.android.app.aodservice.settings.AODSettingsMain 2>&1)"
  echo "aod_mode=$(/system/bin/settings get system aod_mode 2>&1)"
  echo "doze_always_on=$(/system/bin/settings get secure doze_always_on 2>&1)"
  echo "aod_charging_mode=$(/system/bin/settings get system aod_charging_mode 2>&1)"
  echo "aod_tap_to_show_mode=$(/system/bin/settings get system aod_tap_to_show_mode 2>&1)"
  echo "aod_display_mode_auto=$(/system/bin/settings get system aod_display_mode_auto 2>&1)"
  echo "aod_star_main=$(/system/bin/content query --uri "$PROVIDER/aod_star_main" 2>&1)"
  echo "aod_star_clock=$(/system/bin/content query --uri "$PROVIDER/aod_star_clock" 2>&1)"
  echo "aod_service=$(/system/bin/service list 2>/dev/null | grep -i AODManagerService || true)"
  echo "aod_manager=$(/system/bin/dumpsys AODManagerService 2>/dev/null | grep -E 'isAODDefaultOn|AODMode\[' | head -5)"
  /system/bin/dumpsys package com.samsung.android.app.aodservice 2>/dev/null | grep -E 'versionName=|sharedUser=|appId=|codePath=|flags=|signatures=' | head -20
} > "$STATE/report" 2>&1

if [ -f "$STATE/verify_after_boot" ]; then
  rm -f "$STATE/verify_after_boot"
  {
    echo "time=$(date)"
    echo "aod_mode=$(/system/bin/settings get system aod_mode 2>&1)"
    echo "doze_always_on=$(/system/bin/settings get secure doze_always_on 2>&1)"
    echo "aod_tap_to_show_mode=$(/system/bin/settings get system aod_tap_to_show_mode 2>&1)"
    echo "aod_display_mode_auto=$(/system/bin/settings get system aod_display_mode_auto 2>&1)"

    if wait_for_core_services; then
      /system/bin/am force-stop com.samsung.android.app.aodservice
      /system/bin/logcat -b crash -c 2>/dev/null || true
      /system/bin/am start -W -n com.samsung.android.app.aodservice/com.samsung.android.app.aodservice.settings.AODSettingsMainActivity 2>&1
      sleep 12
      echo "pid=$(/system/bin/pidof com.samsung.android.app.aodservice 2>/dev/null || true)"
      /system/bin/ps -A -o PID,USER,NAME 2>/dev/null | grep -i aodservice || true
      echo "--- crash ---"
      /system/bin/logcat -d -b crash -v threadtime 2>/dev/null | tail -160
      echo "--- clock logs ---"
      /system/bin/logcat -d -b main -t 500 -v threadtime 2>/dev/null | grep -iE 'AODService|AODApp|ClockInfoManager|parseClockInfo|clock_aod|clockpack' | tail -120
    else
      echo "Core Android services did not become ready during verification"
    fi
  } > "$STATE/verify-report" 2>&1

  if /system/bin/pidof com.samsung.android.app.aodservice >/dev/null 2>&1; then
    echo "AOD launch verified at $(date)" > "$STATE/verify-status"
  else
    echo "AOD launch failed at $(date)" > "$STATE/verify-status"
  fi
fi
