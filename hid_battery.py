#!/usr/bin/env python3
"""Read battery status of 2.4 GHz / vendor-HID peripherals on Linux.

Pure Python standard library (zero external dependencies).
Supports:
- Linux /sys/class/power_supply/* peripheral batteries (including coarse capacity_level
  that UPower / Quickshell.Services.UPower may report as 0% / Unknown)
- Compx / Nordic 2.4 GHz wireless mice (VXE, ATK, VGN, Attack Shark, Ajazz, Darmoshark,
  Lamzu, Pulsar, MCHOSE, Zaopin, Kysona, Scyrox, Incott, Delux, Dareu, Dark Project, etc.)
  via standard 17-byte 0x08/0x04 HID query on Usage Page 0xFF02
- Logitech HID++ 2.0 receivers & wireless devices (VID 046d) via hidraw (0x1004/0x1000/0x1001)
- Rapoo 2.4 GHz wireless receivers (VID 24ae, e.g. MT760 / VT9 / Gaming Device) via hidraw 0xBB
- OpenRazer wireless mice/keyboards via sysfs (/sys/bus/hid/drivers/razer*)
- Optional installed CLI tools: headsetcontrol, rivalcfg (SteelSeries), solaar (Logitech)
"""

import fcntl
import glob
import json
import os
import re
import select
import shutil
import subprocess
import time


CAPACITY_LEVEL_MAP = {
    "full": 100,
    "high": 75,
    "normal": 50,
    "low": 15,
    "critical": 5,
}

# Known Compx / Nordic 2.4 GHz wireless mouse VIDs (auto-detected via report descriptor too)
COMPX_VIDS = {
    "3554", "25A7", "248A", "373B", "361D", "38B1", "1D57", "3710", "258A", "3553",
}

SYSFS_SYSTEM_PREFIXES = (
    "bat", "cmb", "ac", "acad", "adp", "mains", "usb", "ucsi",
    "macsmc", "sbs", "qcom", "cw2015", "axp", "rk817", "bq27", "max17", "rt94",
)

SYSFS_PERIPHERAL_PREFIXES = (
    "hidpp_battery", "hid-", "sony_controller", "ps-controller", "nintendo",
    "wacom", "apple", "magic", "corsair", "steelseries", "razer", "asus",
    "logitech", "g933", "hyperx", "xbox", "xpad", "steam", "bose", "jabra",
    "roccat", "keychron", "glorious", "dualshock", "dualsense",
)


def clean_name(raw: str) -> str:
    s = " ".join((raw or "").strip().split())
    parts = s.split(" ")
    if len(parts) >= 2 and parts[0].lower() == parts[1].lower():
        s = " ".join(parts[1:])
    return s or "Wireless device"


def read_text(path: str) -> str:
    try:
        with open(path, "r", encoding="utf-8", errors="ignore") as f:
            return f.read().strip()
    except OSError:
        return ""


def parse_uevent(path: str) -> dict:
    out = {}
    txt = read_text(path)
    for line in txt.splitlines():
        if "=" in line:
            k, v = line.split("=", 1)
            out[k.strip()] = v.strip()
    return out


def parse_hid_id(raw: str):
    """Parse HID_ID=BUS:VENDOR:PRODUCT into (bus, vid4, pid4) uppercase hex."""
    m = re.match(r"^([0-9A-Fa-f]{4}):([0-9A-Fa-f]{4,8}):([0-9A-Fa-f]{4,8})$", (raw or "").strip())
    if not m:
        return None
    bus = m.group(1).upper()
    vid = m.group(2)[-4:].upper()
    pid = m.group(3)[-4:].upper()
    return bus, vid, pid


def normalize_mac(raw: str) -> str:
    if not raw:
        return ""
    s = raw.strip().upper().replace("-", ":").replace("_", ":")
    m = re.search(r"([0-9A-F]{2}(?::[0-9A-F]{2}){5})", s)
    return m.group(1) if m else ""


def enumerate_hidraw() -> list:
    nodes = []
    for entry in sorted(glob.glob("/sys/class/hidraw/hidraw*")):
        hid_name = os.path.basename(entry)
        ue = parse_uevent(os.path.join(entry, "device", "uevent"))
        parsed = parse_hid_id(ue.get("HID_ID", ""))
        if not parsed:
            continue
        bus, vid, pid = parsed
        desc_path = os.path.join(entry, "device", "report_descriptor")
        try:
            desc = open(desc_path, "rb").read()
        except OSError:
            desc = b""
        nodes.append({
            "hid_name": hid_name,
            "dev_path": f"/dev/{hid_name}",
            "bus": bus,
            "vid": vid,
            "pid": pid,
            "name": clean_name(ue.get("HID_NAME", "")),
            "uniq": ue.get("HID_UNIQ", ""),
            "phys": ue.get("HID_PHYS", ""),
            "desc": desc,
        })
    return nodes


# ---------------------------------------------------------------------------
# 1. Linux /sys/class/power_supply/* peripheral batteries (world-readable)
# ---------------------------------------------------------------------------
def scan_sysfs_power_supply() -> list:
    devices = []
    for entry in sorted(glob.glob("/sys/class/power_supply/*")):
        ps_name = os.path.basename(entry)
        low = ps_name.lower()

        ps_type = read_text(os.path.join(entry, "type")).lower()
        if ps_type != "battery":
            continue

        scope = read_text(os.path.join(entry, "scope")).lower()
        is_periph_name = any(low.startswith(p) for p in SYSFS_PERIPHERAL_PREFIXES)
        is_sys_name = any(low.startswith(p) for p in SYSFS_SYSTEM_PREFIXES)

        if scope == "system":
            continue
        if scope != "device" and (is_sys_name or not is_periph_name):
            continue

        present = read_text(os.path.join(entry, "present"))
        if present == "0":
            continue

        pct = -1
        cap_raw = read_text(os.path.join(entry, "capacity"))
        if cap_raw:
            try:
                val = int(round(float(cap_raw)))
                if 0 <= val <= 100:
                    pct = val
            except ValueError:
                pass

        cap_level = read_text(os.path.join(entry, "capacity_level")).lower()
        if pct < 0 and cap_level in CAPACITY_LEVEL_MAP:
            pct = CAPACITY_LEVEL_MAP[cap_level]

        status = read_text(os.path.join(entry, "status")).lower()
        charging = status in ("charging",)
        if pct < 0:
            continue
        if pct == 0 and status in ("", "unknown") and cap_level in ("", "unknown"):
            continue

        model = read_text(os.path.join(entry, "model_name"))
        mfr = read_text(os.path.join(entry, "manufacturer"))
        serial = read_text(os.path.join(entry, "serial_number"))
        if not model:
            dev_ue = parse_uevent(os.path.join(entry, "device", "uevent"))
            model = dev_ue.get("HID_NAME", "") or dev_ue.get("PRODUCT", "")
        if mfr and model and mfr.lower() not in model.lower():
            name = clean_name(f"{mfr} {model}")
        else:
            name = clean_name(model or ps_name)

        mac = normalize_mac(serial) or normalize_mac(ps_name)
        real_path = ""
        try:
            real_path = os.path.realpath(entry).lower()
        except OSError:
            pass
        transport = "bluetooth" if (mac or "bluetooth" in real_path or "0005:" in real_path) else "radio"

        devices.append({
            "id": mac if mac else f"sysfs:{ps_name}",
            "mac": mac,
            "nativePath": ps_name,
            "name": name,
            "iconHint": f"{ps_name} {name} wireless",
            "battery": pct,
            "charging": charging,
            "transport": transport,
            "needsPermission": False,
            "source": "sysfs",
        })
    return devices


# ---------------------------------------------------------------------------
# 2. Compx / Nordic 2.4 GHz mice (17-byte 0x08/0x04 HID query on 0xFF02)
# ---------------------------------------------------------------------------
def _ioc(direction: int, ioc_type: int, nr: int, size: int) -> int:
    return (direction << 30) | (size << 16) | (ioc_type << 8) | nr


def _hidiocsfeature(length: int) -> int:
    return _ioc(3, ord("H"), 0x06, length)


def _hidiocgfeature(length: int) -> int:
    return _ioc(3, ord("H"), 0x07, length)


def _parse_compx_response(data: bytes):
    if not data or len(data) < 8:
        return None
    if data[0] != 0x08 or data[1] != 0x04:
        return None
    # Standard 17-byte Compx response: [0x08, 0x04, 0, 0, 0, 0x02, pct, chg, vHi, vLo, ..., chk]
    if len(data) >= 17:
        chk_ok = ((sum(data[:17]) & 0xFF) == 0x55)
        if not chk_ok and data[5] != 0x02:
            return None
    elif data[5] != 0x02:
        return None
    pct = int(data[6])
    if 0 <= pct <= 100:
        charging = bool(data[7] != 0)
        return pct, charging
    return None


def read_compx_hidraw(dev_path: str, timeout: float = 0.75):
    """Query battery via standard 17-byte Compx 0x08/0x04 HID packet."""
    pkt = bytes([0x08, 0x04]) + b"\x00" * 14 + bytes([0x49])
    fd = os.open(dev_path, os.O_RDWR | os.O_NONBLOCK)
    try:
        # Drain any stale input reports first
        while True:
            r, _, _ = select.select([fd], [], [], 0)
            if not r:
                break
            try:
                if not os.read(fd, 64):
                    break
            except BlockingIOError:
                break

        # Method A: Output report write + Input report read
        try:
            os.write(fd, pkt)
            deadline = time.monotonic() + timeout
            while True:
                rem = deadline - time.monotonic()
                if rem <= 0:
                    break
                r, _, _ = select.select([fd], [], [], min(0.15, rem))
                if not r:
                    continue
                try:
                    data = os.read(fd, 64)
                except BlockingIOError:
                    continue
                parsed = _parse_compx_response(data)
                if parsed is not None:
                    return parsed
        except OSError:
            pass

        # Method B: HID Feature report fallback (HIDIOCSFEATURE + HIDIOCGFEATURE)
        try:
            buf = bytearray(pkt)
            fcntl.ioctl(fd, _hidiocsfeature(len(buf)), buf)
            time.sleep(0.06)
            resp = bytearray(17)
            resp[0] = 0x08
            fcntl.ioctl(fd, _hidiocgfeature(len(resp)), resp)
            parsed = _parse_compx_response(bytes(resp))
            if parsed is not None:
                return parsed
        except OSError:
            pass

        return None, False
    finally:
        os.close(fd)


def scan_compx(nodes: list) -> tuple:
    candidates = {}
    for n in nodes:
        if n["bus"] != "0003":  # USB 2.4 GHz dongle / wired receiver
            continue
        desc = n["desc"]
        has_ff02 = (b"\x06\x02\xff" in desc)
        has_08 = (b"\x85\x08" in desc)
        if not (has_08 and (has_ff02 or n["vid"] in COMPX_VIDS)):
            continue
        key = f"compx:{n['vid']}:{n['pid']}:{n['uniq'] or n['phys'] or n['hid_name']}"
        # Prefer the interface explicitly declaring Usage Page 0xFF02
        if key not in candidates or has_ff02:
            candidates[key] = n

    devices = []
    handled_keys = set()
    for key, n in candidates.items():
        pct = -1
        charging = False
        needs_perm = False
        try:
            res_pct, res_chg = read_compx_hidraw(n["dev_path"])
            if res_pct is not None:
                pct = res_pct
                charging = res_chg
                handled_keys.add(f"{n['vid']}:{n['pid']}")
        except PermissionError:
            needs_perm = True
        except OSError:
            pass

        if pct < 0 and not needs_perm and n["vid"] not in COMPX_VIDS:
            # Avoid false positives on arbitrary non-Compx devices that didn't answer 0x08/0x04
            continue

        devices.append({
            "id": f"compx:{n['vid'].lower()}:{n['pid'].lower()}:{n['uniq'] or n['hid_name']}",
            "name": n["name"] or "Wireless Mouse",
            "iconHint": f"mouse wireless {n['name']}",
            "battery": pct,
            "charging": charging,
            "transport": "radio",
            "vid": n["vid"].lower(),
            "pid": n["pid"].lower(),
            "needsPermission": needs_perm,
            "source": "hidraw",
        })
    return devices, handled_keys


# ---------------------------------------------------------------------------
# 3. Logitech HID++ 2.0 direct hidraw query (VID 046d fallback)
# ---------------------------------------------------------------------------
def _hidpp_xfer(fd: int, dev_idx: int, feat_idx: int, func_id: int, params: bytes = b"", timeout: float = 0.25):
    sw_id = 0x0A
    pkt = bytearray(20)
    pkt[0] = 0x11
    pkt[1] = dev_idx
    pkt[2] = feat_idx
    pkt[3] = ((func_id & 0x0F) << 4) | sw_id
    pkt[4:4 + len(params)] = params[:16]

    try:
        os.write(fd, bytes(pkt))
    except OSError:
        return None

    deadline = time.monotonic() + timeout
    while True:
        rem = deadline - time.monotonic()
        if rem <= 0:
            return None
        r, _, _ = select.select([fd], [], [], min(0.08, rem))
        if not r:
            continue
        try:
            data = os.read(fd, 64)
        except BlockingIOError:
            continue
        except OSError:
            return None
        if len(data) < 7:
            continue
        if data[0] not in (0x10, 0x11):
            continue
        if data[1] != dev_idx:
            continue
        # HID++ 1.0/2.0 error report
        if data[2] in (0x8F, 0xFF):
            return None
        if data[2] == feat_idx and (data[3] & 0x0F) == sw_id:
            return data


def _hidpp_find_feature(fd: int, dev_idx: int, feature_id: int) -> int:
    hi = (feature_id >> 8) & 0xFF
    lo = feature_id & 0xFF
    resp = _hidpp_xfer(fd, dev_idx, 0x00, 0x00, bytes([hi, lo]))
    if resp and len(resp) >= 5 and resp[4] != 0:
        return int(resp[4])
    return 0


def _hidpp_read_name(fd: int, dev_idx: int) -> str:
    fidx = _hidpp_find_feature(fd, dev_idx, 0x0005)
    if not fidx:
        return ""
    len_resp = _hidpp_xfer(fd, dev_idx, fidx, 0x00)
    if not len_resp or len(len_resp) < 5:
        return ""
    total = min(48, int(len_resp[4]))
    if total <= 0:
        return ""
    out = bytearray()
    while len(out) < total:
        chunk = _hidpp_xfer(fd, dev_idx, fidx, 0x01, bytes([len(out)]))
        if not chunk or len(chunk) < 5:
            break
        out.extend(chunk[4:min(len(chunk), 4 + (total - len(out)))])
    return clean_name(out.decode("utf-8", errors="ignore").rstrip("\x00"))


def _hidpp_read_battery_for_slot(fd: int, dev_idx: int):
    # Try 0x1004 Unified Battery first
    f_uni = _hidpp_find_feature(fd, dev_idx, 0x1004)
    if f_uni:
        resp = _hidpp_xfer(fd, dev_idx, f_uni, 0x01)
        if resp and len(resp) >= 7:
            pct = int(resp[4])
            status = int(resp[6])
            if 0 <= pct <= 100:
                return pct, (status in (1, 2, 3))

    # Try 0x1000 Battery Level Status
    f_bat = _hidpp_find_feature(fd, dev_idx, 0x1000)
    if f_bat:
        resp = _hidpp_xfer(fd, dev_idx, f_bat, 0x00)
        if resp and len(resp) >= 7:
            pct = int(resp[4])
            status = int(resp[6])
            if 0 <= pct <= 100:
                return pct, (status in (1, 2, 3))

    # Try 0x1001 Battery Voltage
    f_volt = _hidpp_find_feature(fd, dev_idx, 0x1001)
    if f_volt:
        resp = _hidpp_xfer(fd, dev_idx, f_volt, 0x00)
        if resp and len(resp) >= 7:
            mv = (int(resp[4]) << 8) | int(resp[5])
            flags = int(resp[6])
            if 3000 <= mv <= 4500:
                pct = max(0, min(100, round((mv - 3500) * 100 / 680)))
                return pct, bool(flags & 0x80)
    return None


def scan_logitech_hidpp(nodes: list, sysfs_devices: list) -> list:
    # Skip direct hidraw polling if kernel hid-logitech-hidpp already exposed battery in sysfs
    if any("hidpp" in d.get("nativePath", "").lower() for d in sysfs_devices):
        return []

    receivers = {}
    for n in nodes:
        if n["vid"] != "046D":
            continue
        desc = n["desc"]
        if b"\x06\x00\xff" not in desc or (b"\x85\x11" not in desc and b"\x85\x10" not in desc):
            continue
        key = f"{n['vid']}:{n['pid']}:{n['uniq'] or n['phys'] or n['hid_name']}"
        if key not in receivers or b"\x85\x11" in desc:
            receivers[key] = n

    devices = []
    for n in receivers.values():
        try:
            fd = os.open(n["dev_path"], os.O_RDWR | os.O_NONBLOCK)
        except PermissionError:
            devices.append({
                "id": f"logitech:{n['pid'].lower()}:{n['uniq'] or n['hid_name']}",
                "name": n["name"] or "Logitech Wireless",
                "iconHint": f"logitech wireless {n['name']}",
                "battery": -1,
                "charging": False,
                "transport": "radio",
                "vid": "046d",
                "pid": n["pid"].lower(),
                "needsPermission": True,
                "source": "hidraw",
            })
            continue
        except OSError:
            continue

        try:
            # Drain buffered reports
            while True:
                r, _, _ = select.select([fd], [], [], 0)
                if not r:
                    break
                try:
                    if not os.read(fd, 64):
                        break
                except BlockingIOError:
                    break

            # Try direct wireless/USB device (0xFF) first, then receiver slots 1..6
            slots = [0xFF, 1, 2, 3, 4, 5, 6]
            for slot in slots:
                res = _hidpp_read_battery_for_slot(fd, slot)
                if res is None:
                    continue
                pct, chg = res
                dev_name = _hidpp_read_name(fd, slot) or n["name"] or "Logitech Wireless"
                devices.append({
                    "id": f"logitech:{n['pid'].lower()}:{slot}",
                    "name": dev_name,
                    "iconHint": f"logitech wireless {dev_name}",
                    "battery": pct,
                    "charging": chg,
                    "transport": "radio",
                    "vid": "046d",
                    "pid": n["pid"].lower(),
                    "needsPermission": False,
                    "source": "hidraw",
                })
                if slot == 0xFF:
                    break
        finally:
            os.close(fd)
    return devices


# ---------------------------------------------------------------------------
# 4. Rapoo 2.4 GHz wireless receivers (VID 24ae, passive 0xBB telemetry)
# ---------------------------------------------------------------------------
def read_rapoo_hidraw(dev_path: str, timeout: float = 2.6):
    """Listen passively for a 7-byte Rapoo 0xBB telemetry report on hidraw."""
    fd = os.open(dev_path, os.O_RDONLY | os.O_NONBLOCK)
    try:
        deadline = time.monotonic() + timeout
        while True:
            rem = deadline - time.monotonic()
            if rem <= 0:
                return None, False
            r, _, _ = select.select([fd], [], [], min(0.4, rem))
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


def scan_rapoo(nodes: list, compx_handled: set) -> list:
    found = {}
    for n in nodes:
        if n["vid"] != "24AE":
            continue
        if f"{n['vid']}:{n['pid']}" in compx_handled:
            continue
        has_bb = (b"\x85\xbb" in n["desc"])
        uniq = n["uniq"] or f"{n['vid']}:{n['pid']}"
        key = f"rapoo:{n['vid']}:{n['pid']}:{uniq}"
        if key not in found or has_bb:
            found[key] = {
                "key": key,
                "name": n["name"] or "Rapoo Wireless Mouse",
                "dev_path": n["dev_path"],
                "has_bb": has_bb,
                "vid": n["vid"].lower(),
                "pid": n["pid"].lower(),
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
        devices.append({
            "id": info["key"],
            "name": info["name"],
            "iconHint": "mouse rapoo wireless",
            "battery": pct,
            "charging": charging,
            "transport": "radio",
            "vid": info["vid"],
            "pid": info["pid"],
            "needsPermission": needs_perm,
            "source": "hidraw",
        })
    return devices


# ---------------------------------------------------------------------------
# 5. OpenRazer sysfs (/sys/bus/hid/drivers/razer*)
# ---------------------------------------------------------------------------
def scan_openrazer() -> list:
    devices = []
    seen = set()
    for chg_file in sorted(glob.glob("/sys/bus/hid/drivers/razer*/*/charge_level")):
        dev_dir = os.path.dirname(chg_file)
        if dev_dir in seen:
            continue
        seen.add(dev_dir)
        try:
            raw_lvl = int(read_text(chg_file))
        except ValueError:
            continue
        pct = max(0, min(100, round(raw_lvl * 100 / 255)))
        charging = read_text(os.path.join(dev_dir, "charge_status")) == "1"
        name = clean_name(read_text(os.path.join(dev_dir, "device_type")) or "Razer Wireless")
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


# ---------------------------------------------------------------------------
# 6. Optional installed CLI utilities (headsetcontrol, rivalcfg, solaar)
# ---------------------------------------------------------------------------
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


def scan_rivalcfg() -> list:
    exe = shutil.which("rivalcfg")
    if not exe:
        return []
    try:
        proc = subprocess.run(
            [exe, "--battery-level"],
            capture_output=True,
            text=True,
            timeout=3,
            check=False,
        )
        if proc.returncode != 0 or not proc.stdout.strip():
            return []
        txt = proc.stdout.strip()
    except (OSError, subprocess.SubprocessError):
        return []

    m = re.search(r"(\d{1,3})\s*%", txt)
    if not m:
        return []
    pct = max(0, min(100, int(m.group(1))))
    charging = "charging" in txt.lower() and "discharging" not in txt.lower()
    return [{
        "id": "rivalcfg:steelseries",
        "name": "SteelSeries Wireless Mouse",
        "iconHint": "mouse steelseries wireless",
        "battery": pct,
        "charging": charging,
        "transport": "radio",
        "needsPermission": False,
        "source": "rivalcfg",
    }]


def scan_solaar(already_have_logitech: bool) -> list:
    if already_have_logitech:
        return []
    exe = shutil.which("solaar")
    if not exe:
        return []
    try:
        proc = subprocess.run(
            [exe, "show"],
            capture_output=True,
            text=True,
            timeout=4,
            check=False,
        )
        if proc.returncode != 0 or not proc.stdout.strip():
            return []
        txt = proc.stdout
    except (OSError, subprocess.SubprocessError):
        return []

    devices = []
    cur_name = ""
    got_battery = False
    for line in txt.splitlines():
        # Receiver headers start at column 0 — reset current device state
        if line and not line[0].isspace():
            cur_name = ""
            got_battery = False
            continue
        # Solaar device lines have exactly two leading spaces: "  1: MX Master 3"
        nm = re.match(r"^ {2}\d+:\s+(.+?)\s*$", line)
        if nm:
            cur_name = clean_name(nm.group(1))
            got_battery = False
            continue
        if cur_name and not got_battery and re.match(r"^\s+Battery:", line, re.I):
            low = line.lower()
            bm = re.search(r"(\d{1,3})\s*%", line)
            pct = -1
            if bm:
                pct = max(0, min(100, int(bm.group(1))))
            else:
                solaar_levels = dict(CAPACITY_LEVEL_MAP, good=75)
                for lvl_k, lvl_v in solaar_levels.items():
                    if re.search(rf"\b{lvl_k}\b", low):
                        pct = lvl_v
                        break
            if pct >= 0:
                charging = "recharging" in low or ("charging" in low and "discharging" not in low)
                devices.append({
                    "id": f"solaar:{cur_name.lower()}",
                    "name": cur_name,
                    "iconHint": f"logitech wireless {cur_name}",
                    "battery": pct,
                    "charging": charging,
                    "transport": "radio",
                    "needsPermission": False,
                    "source": "solaar",
                })
                got_battery = True
    return devices


def main():
    nodes = enumerate_hidraw()
    out = []

    sysfs_devs = scan_sysfs_power_supply()
    out.extend(sysfs_devs)

    compx_devs, compx_handled = scan_compx(nodes)
    out.extend(compx_devs)

    logi_devs = scan_logitech_hidpp(nodes, sysfs_devs)
    out.extend(logi_devs)

    out.extend(scan_rapoo(nodes, compx_handled))
    out.extend(scan_openrazer())
    out.extend(scan_headsetcontrol())
    out.extend(scan_rivalcfg())

    have_logi = bool(logi_devs) or any(
        "hidpp" in d.get("nativePath", "").lower() or "logitech" in d.get("name", "").lower()
        for d in sysfs_devs
    )
    out.extend(scan_solaar(have_logi))

    print(json.dumps(out))


if __name__ == "__main__":
    main()
