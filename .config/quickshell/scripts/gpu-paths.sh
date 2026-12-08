#!/bin/sh
# Finds the sysfs files Stats.qml polls for the GPU and prints four lines:
#   kind   "busy" (file holds a busy %) or "idle" (ms spent idle, a counter)
#   busy   path of that file
#   freq   current clock (MHz, or Hz for amdgpu's hwmon), may be empty
#   temp   temperature in m°C, may be empty
# Prints nothing when the GPU has no such counter (nvidia, unknown drivers).
# Picks the boot_vga card, i.e. the one driving the display, so polling it
# never wakes a sleeping dGPU on a hybrid laptop.

card=
for c in /sys/class/drm/card[0-9]*; do
    case $c in *-*) continue ;; esac
    [ -e "$c/device" ] || continue
    [ -z "$card" ] && card=$c
    if [ "$(cat "$c/device/boot_vga" 2>/dev/null)" = 1 ]; then
        card=$c
        break
    fi
done
[ -n "$card" ] || exit 0

dev=$card/device
driver=$(basename "$(readlink "$dev/driver")")
hwmon=$(ls -d "$dev"/hwmon/hwmon* 2>/dev/null | head -n1)

kind=
busy=
freq=
temp=

case $driver in
amdgpu)
    kind=busy
    busy=$dev/gpu_busy_percent
    freq=$hwmon/freq1_input
    temp=$hwmon/temp1_input
    ;;
i915)
    kind=idle
    busy=$card/gt/gt0/rc6_residency_ms
    [ -e "$busy" ] || busy=$card/power/rc6_residency_ms
    freq=$card/gt_act_freq_mhz
    temp=$hwmon/temp1_input
    ;;
xe)
    kind=idle
    busy=$dev/tile0/gt0/gtidle/idle_residency_ms
    freq=$dev/tile0/gt0/freq0/act_freq
    temp=$hwmon/temp2_input
    ;;
esac

[ -n "$kind" ] && [ -r "$busy" ] || exit 0
[ -r "$freq" ] || freq=
[ -r "$temp" ] || temp=

printf '%s\n%s\n%s\n%s\n' "$kind" "$busy" "$freq" "$temp"
