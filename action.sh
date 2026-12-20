#!/system/bin/sh

rm -f /data/adb/modules/aod-port/disable
mkdir -p /data/adb/aod-port-watchdog
printf '0\n' > /data/adb/aod-port-watchdog/fail_count
rm -f /data/adb/aod-port-watchdog/boot_ok
echo "AOD port watchdog reset. Reboot to retry."
