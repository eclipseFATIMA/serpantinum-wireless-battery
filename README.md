# Wireless devices battery for Serpantinum

A native top bar module, smooth anchored popup, and desktop widget for [Serpantinum](https://serpantinum.dev) that shows battery levels of connected wireless peripherals in real time — with **zero polling and zero subprocesses**:
- **Bluetooth** headphones, earbuds, AirPods, speakers, mice, keyboards, gamepads, phones, watches (via reactive `Quickshell.Bluetooth`);
- **2.4 GHz radio dongles & USB/HID peripherals** — Logitech Unifying / Bolt / Lightspeed (`hidpp`), Razer, SteelSeries, Corsair, HyperX, Keychron, Wacom, DualSense/Xbox controllers (via reactive `Quickshell.Services.UPower`).

## Features

- **Top bar module (`Compact` & `Detailed`):**
  - Device-type icon, optional short name, color-coded battery percentage, and `+N` badge when multiple devices are connected.
  - Supports horizontal and vertical bars, compact mode, and optional auto-hide when no wireless device is connected.
  - **Left click:** opens the anchored popup.
  - **Scroll wheel:** cycles which device is displayed on the bar.
  - **Middle click:** forces a state sync.
- **Anchored popup:**
  - Lists every connected peripheral with connection badge (`Bluetooth` / `2.4 GHz` / `USB / HID`), charging status, progress bar, and click-to-pin.
- **Desktop widget:**
  - Native Serpantinum card showing live wireless device battery bars, automatically sized to fit cleanly without clipping.
- **Low-battery notifications:**
  - Optional one-time alert with hysteresis when any device drops below the configured threshold.

## Permissions

No special permissions are required — the plugin reads device battery changes reactively via `Quickshell.Bluetooth` and `Quickshell.Services.UPower` without running external commands or accessing the network.
