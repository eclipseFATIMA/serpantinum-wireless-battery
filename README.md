# Wireless devices battery for Serpantinum

A native top bar module, blurred anchored popup, and desktop widget for [Serpantinum](https://serpantinum.dev) that shows battery levels of connected wireless peripherals:
- **Bluetooth** headphones, earbuds, AirPods, speakers, mice, keyboards, gamepads, phones, watches (via reactive `Quickshell.Bluetooth`);
- **2.4 GHz radio dongles & USB/HID peripherals** — Logitech Unifying / Bolt / Lightspeed (`hidpp`), Keychron, Wacom, DualSense/Xbox controllers (via reactive `Quickshell.Services.UPower`);
- **Vendor 2.4 GHz receivers not exposed by UPower** — Rapoo 2.4 GHz mice (`VID 24ae`, e.g. MT760 / VT9 / Gaming Device) over `hidraw`, OpenRazer devices via sysfs, and wireless gaming headsets via `headsetcontrol` (when installed).

## Features

- **Top bar module (`Compact` & `Detailed`):**
  - Device-type icon, optional short name, color-coded battery percentage, and `+N` badge when multiple devices are connected.
  - Supports horizontal and vertical bars, compact mode, and optional auto-hide when no wireless device is connected.
  - **Left click:** opens the anchored popup.
  - **Scroll wheel:** cycles which device is displayed on the bar.
  - **Middle click:** forces a refresh.
- **Anchored popup & desktop widget:**
  - Inherits Serpantinum's system blur (`WallpaperBlur`) and opacity settings.
  - Lists every connected peripheral with connection badge (`Bluetooth` / `2.4 GHz` / `USB`), charging status, progress bar, and click-to-pin.
- **Low-battery notifications:**
  - Optional one-time alert with hysteresis when any device drops below the configured threshold.

## Permissions & udev rule (Rapoo 2.4 GHz)

Bluetooth and standard UPower devices are tracked reactively with zero polling. The `exec` permission is used to run the bundled Python helper (`hid_battery.py`) for vendor 2.4 GHz receivers that the Linux kernel does not expose in UPower (Rapoo `hidraw`, OpenRazer sysfs, optional `headsetcontrol`).

Linux restricts `/dev/hidraw*` to root by default. To read live battery percentages from a Rapoo 2.4 GHz receiver without root, add a udev rule scoped to your receiver's vendor and product ID (the popup also displays the exact command for your connected receiver; replace `1870` with your receiver's `idProduct` from `lsusb` if different):

```bash
printf '%s\n' 'SUBSYSTEM=="hidraw", ATTRS{idVendor}=="24ae", ATTRS{idProduct}=="1870", TAG+="uaccess"' | sudo tee /etc/udev/rules.d/70-wireless-hidraw.rules
sudo udevadm control --reload-rules && sudo udevadm trigger --subsystem-match=hidraw
```
