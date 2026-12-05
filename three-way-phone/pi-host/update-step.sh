#!/bin/bash
# Pi Health's system update, one step at a time (run as root by the control API):
#   unlock  - next boot is writable (pi-storage maintenance), then reboot
#   update  - finish half-installed packages, then apt update and full upgrade; only works while unlocked
#   lock    - back to the protected read-only system (pi-storage protect), then reboot
# Everything is written to /srv/pi-data/update-log.txt, which survives reboots.
set -uo pipefail
LOG=/srv/pi-data/update-log.txt
export DEBIAN_FRONTEND=noninteractive
stamp() { echo "$(date '+%H:%M:%S') $*" >> "$LOG"; }
locked() { [[ $(findmnt -n -o FSTYPE /) == overlay ]]; }

case "${1:-}" in
  unlock)
    echo "----- Unlock -----" >> "$LOG"
    /usr/local/sbin/pi-storage maintenance >> "$LOG" 2>&1
    stamp "Unlocked for the next boot. Rebooting now; press Update when the Pi is back."
    sync; shutdown -r +0
    ;;
  update)
    echo "----- Update -----" >> "$LOG"
    if locked; then stamp "The system is still locked. Press Unlock first."; exit 1; fi
    # The boot partition is mounted read-only by default; kernel updates need it writable.
    if ! mount -o remount,rw /boot/firmware >> "$LOG" 2>&1; then stamp "Could not make the boot partition writable."; exit 1; fi
    # Finish any package left half-installed by an earlier run.
    dpkg --configure -a >> "$LOG" 2>&1
    apt-get -y -f install >> "$LOG" 2>&1
    apt-get update >> "$LOG" 2>&1 && apt-get -y full-upgrade >> "$LOG" 2>&1 && apt-get -y autoremove >> "$LOG" 2>&1
    rc=$?
    mount -o remount,ro /boot/firmware >> "$LOG" 2>&1
    stamp "Update finished (exit $rc). Press Lock when you're done."
    exit "$rc"
    ;;
  lock)
    echo "----- Lock -----" >> "$LOG"
    /usr/local/sbin/pi-storage protect >> "$LOG" 2>&1
    stamp "Locked for the next boot. Rebooting now."
    sync; shutdown -r +0
    ;;
  *) echo "Usage: update-step.sh unlock|update|lock" >&2; exit 2 ;;
esac
