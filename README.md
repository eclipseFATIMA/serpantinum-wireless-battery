# Wireless devices battery for Serpantinum

A native top bar module, blurred anchored popup, and desktop widget for [Serpantinum](https://serpantinum.dev) that shows battery levels of connected wireless peripherals:
- **Bluetooth** headphones, earbuds, AirPods, speakers, mice, keyboards, gamepads, phones, watches (via reactive `Quickshell.Bluetooth`);
- **Kernel power supplies & UPower peripherals** — Logitech Unifying / Bolt / Lightspeed (`hidpp`), Keychron, Wacom, DualSense / DualShock / Xbox / Nintendo controllers, Apple Magic devices, Corsair / SteelSeries / ASUS kernel drivers (via `Quickshell.Services.UPower` + `/sys/class/power_supply/*`, including coarse `capacity_level` devices);
- **2.4 GHz gaming mice over `hidraw`** — Compx / Nordic 2.4 GHz receivers (VXE, ATK, VGN, Attack Shark, Ajazz, Darmoshark, Lamzu, Pulsar, MCHOSE, Zaopin, Kysona, Scyrox, Incott, Delux, Dareu, Dark Project, etc.), Logitech HID++ 2.0 fallback (`VID 046d`), and Rapoo 2.4 GHz receivers (`VID 24ae`);
- **Optional Linux peripheral drivers & tools** — OpenRazer (`sysfs`), `headsetcontrol` (50+ wireless headsets), `rivalcfg` (SteelSeries wireless mice), and `solaar` (Logitech).

## Features

- **Top bar module (`Compact` & `Detailed`, `Text` or `Button` style):**
  - Choose between clean text or filled accent pill buttons matching your system corner radius directly in plugin settings.
  - Display multiple connected devices side by side in the bar without opening the popup (configurable `1–6` devices), with device-type icon, optional short name, color-coded battery percentage, and `+N` overflow badge.
  - Supports horizontal, vertical, and grouped bars, with optional auto-hide when no wireless device is connected.
  - **Left click:** opens the anchored popup.
  - **Scroll wheel:** cycles which device is displayed on the bar.
  - **Middle click:** forces a refresh.
- **Anchored popup & desktop widget:**
  - Inherits Serpantinum's system blur (`WallpaperBlur`) and opacity settings.
  - Lists every connected peripheral with connection badge (`Bluetooth` / `2.4 GHz` / `USB`), charging status, progress bar, and click-to-pin.
- **Low-battery notifications:**
  - Optional one-time alert with hysteresis when any device drops below the configured threshold.

## Permissions & udev rules (2.4 GHz `hidraw` receivers)

Bluetooth, UPower, and `/sys/class/power_supply/*` peripherals work out of the box with zero extra setup. The `exec` permission is used to run the bundled standard-library Python helper (`hid_battery.py`) for vendor 2.4 GHz receivers that the Linux kernel does not expose in UPower.

Linux restricts `/dev/hidraw*` to root by default. Whenever a supported 2.4 GHz receiver needs read access, **the popup automatically shows a ready-to-copy udev command tailored to your exact receiver's `idVendor` and `idProduct`** (do not copy another mouse's IDs):

```bash
printf '%s\n' 'SUBSYSTEM=="hidraw", ATTRS{idVendor}=="<VID>", ATTRS{idProduct}=="<PID>", TAG+="uaccess"' | sudo tee -a /etc/udev/rules.d/70-wireless-hidraw.rules
sudo udevadm control --reload-rules && sudo udevadm trigger --action=add --subsystem-match=hidraw
```

Replace `<VID>` and `<PID>` with your receiver's 4-digit hex vendor and product IDs from `lsusb` (or copy the exact command shown in the popup).
