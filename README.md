# Wireless Devices Battery for Serpantinum

A native top bar module, smooth anchored popup, and desktop widget for [Serpantinum](https://serpantinum.dev) that shows battery levels of **all connected wireless peripherals**:
- **Bluetooth** headphones, earbuds, AirPods, speakers, mice, keyboards, gamepads, phones, watches (via BlueZ D-Bus);
- **2.4 GHz Radio Dongles** — Logitech Unifying / Bolt / Lightspeed (`hidpp`), Razer, SteelSeries, Corsair, HyperX, Keychron, Wacom, wireless gaming mice & headsets (via UPower per-device queries);
- **USB / HID Rechargeable Peripherals** — controllers (DualSense, DualShock, Xbox), drawing tablets, and wired-charging peripherals.

## Features

- **Top Bar Module (`Compact` & `Detailed`):**
  - Device-type icon, optional short name, color-coded battery percentage, and `+N` badge for multiple connected peripherals.
  - Supports horizontal and vertical bars, compact mode, and optional auto-hide when no wireless device is connected.
  - **Left click:** opens the smooth anchored popup.
  - **Scroll wheel:** cycles which device is displayed on the bar.
  - **Middle click:** refreshes battery state immediately.
- **Anchored Popup:**
  - Lists every connected peripheral with connection badge (`Bluetooth` / `2.4 GHz` / `USB / HID`), charging status, progress bar, refresh button, and click-to-pin.
- **Desktop Widget:**
  - Native Serpantinum card showing live wireless device battery bars.
- **Low-battery Notifications:**
  - Optional one-time alert with hysteresis when any device drops below the configured threshold.

## Permissions

- `exec`: queries local BlueZ D-Bus (`busctl`) and UPower (`upower -e` / `upower -i <peripheral>`) — never contacts the internet.
- `network`: reads `plugin.network.bluetoothEnabled` so BlueZ polling is skipped when Bluetooth is off while 2.4 GHz / USB peripherals continue updating.
