#!/usr/bin/env python3
"""Read battery status of 2.4 GHz / vendor-HID peripherals not exposed by UPower.

Supports:
- Rapoo 2.4 GHz wireless receivers (VID 24ae, e.g. MT760 / VT9 / Gaming Device) via hidraw 0xBB packets
- OpenRazer wireless mice/keyboards via sysfs (/sys/bus/hid/drivers/razer*)
- Wireless gaming headsets via headsetcontrol (if installed)
"""

import glob
import json
import os
import re
import select
import shutil
import subprocess
import time


def clean_name(raw: str) -> str:
    s = " ".join((raw or "").strip().split())
    parts = s.split(" ")
    if len(parts) >= 2 and parts[0].lower() == parts[1].lower():
        s = " ".join(parts[1:])
    return s or "Wireless device"


def parse_uevent(path: str) -> dict:
    out = {}
    try:
        with open(path, "r", encoding="utf-8", errors="ignore") as f:
            for line in f:
                if "=" in line:
                    k, v = line.strip().split("=", 1)
                    out[k] = v
    except OSError:
        pass
    return out


def read_rapoo_hidraw(dev_path: str, timeout: float = 4.2):
    """Listen passively for a 7-byte Rapoo 0xBB telemetry report on hidraw."""
    fd = os.open(dev_path, os.O_RDONLY | os.O_NONBLOCK)
    try:
        deadline = time.monotonic() + timeout
        while True:
            rem = deadline - time.monotonic()
            if rem <= 0:
                return None, False
            r, _, _ = select.select([fd], [], [], min(0.5, rem))
            if not r:
                continue
            try:
                data = os.read(fd, 64)
            except BlockingIOError:
                continue
            if not data:
                continue
            # Rapoo 24ae:1870 / MT760 / VT9 0xBB telemetry report:
            # [0xBB, 0xB0, ..., connType, chargeState (0x01=discharging, 0x02=charging), batteryPct (0..100)]
            if data[0] == 0xBB and len(data) >= 7:
                pct = int(data[6])
                if 0 <= pct <= 100:
                    charging = (data[5] == 0x02)
                    return pct, charging
    finally:
        os.close(fd)


def scan_rapoo() -> list:
    found = {}
    for entry in sorted(glob.glob("/sys/class/hidraw/hidraw*")):
        hid_name = os.path.basename(entry)
        ue = parse_uevent(os.path.join(entry, "device", "uevent"))
        hid_id = ue.get("HID_ID", "").upper()
        # Format: BUS:VENDOR:PRODUCT e.g. 0003:000024AE:00001870
        m = re.match(r"^[0-9A-F]{4}:0000([0-9A-F]{4}):0000([0-9A-F]{4})$", hid_id)
        if not m:
            continue
        vid, pid = m.group(1), m.group(2)
        if vid != "24AE":
            continue

        desc_path = os.path.join(entry, "device", "report_descriptor")
        try:
            desc = open(desc_path, "rb").read()
        except OSError:
            desc = b""

        # Prefer the interface carrying vendor Report ID 0xBB (Usage Page 0xFF00 + Report ID 0xBB)
        has_bb = (b"\x85\xbb" in desc)
        uniq = ue.get("HID_UNIQ", "") or f"{vid}:{pid}"
        key = f"rapoo:{vid}:{pid}:{uniq}"
        name = clean_name(ue.get("HID_NAME", "Rapoo Wireless Mouse"))

        if key not in found or has_bb:
            found[key] = {
                "key": key,
                "name": name,
                "dev_path": f"/dev/{hid_name}",
                "has_bb": has_bb,
                "vid_pid": f"{vid.lower()}:{pid.lower()}",
            }

    devices = []
    for info in found.values():
        pct = -1
        charging = False
        needs_perm = False
        if info["has_bb"]:
            try:
                res_pct, res_chg = read_rapoo_hidraw(info["dev_path"])
                if res_pct is not None:
                    pct = res_pct
                    charging = res_chg
            except PermissionError:
                needs_perm = True
            except OSError:
                pass
        vp = info["vid_pid"].split(":")
        devices.append({
            "id": info["key"],
            "name": info["name"],
            "iconHint": "mouse rapoo wireless",
            "battery": pct,
            "charging": charging,
            "transport": "radio",
            "vid": vp[0],
            "pid": vp[1] if len(vp) > 1 else "",
            "needsPermission": needs_perm,
            "source": "hidraw",
        })
    return devices


def scan_openrazer() -> list:
    devices = []
    seen = set()
    for chg_file in sorted(glob.glob("/sys/bus/hid/drivers/razer*/*/charge_level")):
        dev_dir = os.path.dirname(chg_file)
        if dev_dir in seen:
            continue
        seen.add(dev_dir)
        try:
            raw_lvl = int(open(chg_file, "r", encoding="utf-8").read().strip())
        except (OSError, ValueError):
            continue
        pct = max(0, min(100, round(raw_lvl * 100 / 255)))
        charging = False
        st_path = os.path.join(dev_dir, "charge_status")
        try:
            charging = open(st_path, "r", encoding="utf-8").read().strip() == "1"
        except OSError:
            pass
        name = "Razer Wireless"
        dt_path = os.path.join(dev_dir, "device_type")
        try:
            t = open(dt_path, "r", encoding="utf-8").read().strip()
            if t:
                name = clean_name(t)
        except OSError:
            pass
        hint = "mouse razer" if "mouse" in dev_dir.lower() else ("keyboard razer" if "kbd" in dev_dir.lower() else "razer wireless")
        devices.append({
            "id": "razer:" + os.path.basename(dev_dir),
            "name": name,
            "iconHint": hint,
            "battery": pct,
            "charging": charging,
            "transport": "radio",
            "needsPermission": False,
            "source": "openrazer",
        })
    return devices


def scan_headsetcontrol() -> list:
    exe = shutil.which("headsetcontrol")
    if not exe:
        return []
    try:
        proc = subprocess.run(
            [exe, "-b", "-o", "json"],
            capture_output=True,
            text=True,
            timeout=3,
            check=False,
        )
        if proc.returncode != 0 or not proc.stdout.strip():
            return []
        payload = json.loads(proc.stdout)
    except (OSError, subprocess.SubprocessError, json.JSONDecodeError):
        return []

    devices = []
    for dev in payload.get("devices", []) or []:
        bat = dev.get("battery") or {}
        status = str(bat.get("status", "")).upper()
        if status == "BATTERY_UNAVAILABLE":
            continue
        level = bat.get("level")
        pct = int(level) if isinstance(level, (int, float)) and 0 <= level <= 100 else -1
        charging = (status == "BATTERY_CHARGING")
        name = clean_name(dev.get("device") or dev.get("product") or "Wireless Headset")
        vid = str(dev.get("id_vendor", ""))
        pid = str(dev.get("id_product", ""))
        devices.append({
            "id": f"headsetcontrol:{vid}:{pid}:{name}",
            "name": name,
            "iconHint": "headset wireless",
            "battery": pct,
            "charging": charging,
            "transport": "radio",
            "needsPermission": False,
            "source": "headsetcontrol",
        })
    return devices


def main():
    out = []
    out.extend(scan_rapoo())
    out.extend(scan_openrazer())
    out.extend(scan_headsetcontrol())
    print(json.dumps(out))


if __name__ == "__main__":
    main()
