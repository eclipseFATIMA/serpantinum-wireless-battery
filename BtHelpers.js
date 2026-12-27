.pragma library

function normalizeMac(raw) {
    if (!raw) return "";
    var s = String(raw).trim().toUpperCase().replace(/[-_]/g, ":");
    var m = s.match(/([0-9A-F]{2}(?::[0-9A-F]{2}){5})/);
    return m ? m[1] : "";
}

function isPeripheralUpowerPath(path) {
    var p = String(path || "").trim();
    if (p === "") return false;
    var base = p.split("/").pop();
    var low = base.toLowerCase();
    // Exclude internal system power supplies and DisplayDevice
    if (low === "displaydevice") return false;
    if (low.indexOf("line_power") === 0) return false;
    if (/^battery_(bat|cmb|batt|macsmc|axp|bq|cw2015|rk817|sbs|ac)/i.test(base)) return false;
    return true;
}

function detectTransport(path, nativePath, model, vendor, serial) {
    var hay = (String(path || "") + " " + String(nativePath || "") + " " + String(model || "") + " " + String(vendor || "") + " " + String(serial || "")).toLowerCase();
    if (/dev_[0-9a-f_]{17}|bluez|bluetooth/.test(hay)) {
        return "bluetooth";
    }
    if (/hidpp|unifying|bolt|lightspeed|2\.4|dongle|receiver|wireless|rf|slipstream|razer|steelseries|hyperx|corsair|logitech|keychron|glorious|pulsar|lamzu|finalmouse|wacom|hid-/.test(hay)) {
        return "radio";
    }
    return "hid";
}

function deviceIcon(iconHint, name) {
    var hint = String(iconHint || "").toLowerCase();
    var nm = String(name || "").toLowerCase();

    if (hint.indexOf("headset") !== -1 || nm.indexOf("headset") !== -1 || nm.indexOf("airpods") !== -1 || nm.indexOf("buds") !== -1 || nm.indexOf("earbud") !== -1 || nm.indexOf("pods") !== -1) {
        return "󰋎";
    }
    if (hint.indexOf("headphone") !== -1 || nm.indexOf("headphone") !== -1 || nm.indexOf("wh-1000") !== -1 || nm.indexOf("xm") !== -1 || nm.indexOf("bose") !== -1 || nm.indexOf("jbl") !== -1 || nm.indexOf("beats") !== -1 || nm.indexOf("cloud") !== -1 || nm.indexOf("arctis") !== -1 || nm.indexOf("barracuda") !== -1) {
        return "󰋋";
    }
    if (hint.indexOf("speaker") !== -1 || hint.indexOf("audio-card") !== -1 || nm.indexOf("speaker") !== -1 || nm.indexOf("soundbar") !== -1) {
        return "󰓃";
    }
    if (hint.indexOf("mouse") !== -1 || nm.indexOf("mouse") !== -1 || nm.indexOf("mx master") !== -1 || nm.indexOf("mx anywhere") !== -1 || nm.indexOf("superlight") !== -1 || nm.indexOf("g pro") !== -1 || nm.indexOf("deathadder") !== -1 || nm.indexOf("viper") !== -1 || nm.indexOf("basilisk") !== -1 || nm.indexOf("aerox") !== -1 || nm.indexOf("trackpad") !== -1) {
        return "󰍽";
    }
    if (hint.indexOf("keyboard") !== -1 || nm.indexOf("keyboard") !== -1 || nm.indexOf("keychron") !== -1 || nm.indexOf("kbd") !== -1 || nm.indexOf("mx keys") !== -1 || nm.indexOf("nuphy") !== -1 || nm.indexOf("wooting") !== -1) {
        return "󰌌";
    }
    if (hint.indexOf("gaming") !== -1 || hint.indexOf("joystick") !== -1 || hint.indexOf("controller") !== -1 || nm.indexOf("controller") !== -1 || nm.indexOf("dualsense") !== -1 || nm.indexOf("dualshock") !== -1 || nm.indexOf("xbox") !== -1 || nm.indexOf("gamepad") !== -1 || nm.indexOf("8bitdo") !== -1) {
        return "󰊗";
    }
    if (hint.indexOf("phone") !== -1 || nm.indexOf("iphone") !== -1 || nm.indexOf("pixel") !== -1 || nm.indexOf("galaxy") !== -1 || nm.indexOf("phone") !== -1) {
        return "󰏲";
    }
    if (hint.indexOf("watch") !== -1 || nm.indexOf("watch") !== -1 || nm.indexOf("band") !== -1) {
        return "󰖉";
    }
    if (hint.indexOf("tablet") !== -1 || hint.indexOf("pen") !== -1 || hint.indexOf("wacom") !== -1 || nm.indexOf("pencil") !== -1 || nm.indexOf("stylus") !== -1 || nm.indexOf("wacom") !== -1) {
        return "󰏪";
    }
    if (hint.indexOf("hidpp") !== -1 || hint.indexOf("wireless") !== -1 || hint.indexOf("hid-") !== -1) {
        return "󰐻";
    }
    return "󰂯";
}

function batteryGlyph(pct, charging) {
    var p = Number(pct);
    if (isNaN(p) || p < 0) return "󰂑";
    if (charging) return "󰂄";
    if (p >= 95) return "󰁹";
    if (p >= 85) return "󰂂";
    if (p >= 75) return "󰂁";
    if (p >= 65) return "󰂀";
    if (p >= 55) return "󰁿";
    if (p >= 45) return "󰁾";
    if (p >= 35) return "󰁽";
    if (p >= 25) return "󰁼";
    if (p >= 15) return "󰁻";
    return "󰁺";
}

function batteryColor(theme, pct, charging, lowThreshold) {
    if (!theme) return "#cdd6f4";
    var p = Number(pct);
    var low = Math.max(5, Math.min(50, Number(lowThreshold) || 20));
    if (isNaN(p) || p < 0) return theme.subtext0;
    if (charging) return theme.green;
    if (p <= Math.max(5, Math.floor(low * 0.55))) return theme.red;
    if (p <= low) return theme.peach;
    if (p >= 80) return theme.green;
    return theme.text;
}

function parseBluezJson(rawText) {
    var out = { ok: false, powered: true, hasAdapter: false, devices: [] };
    if (typeof rawText !== "string" || rawText.trim() === "") return out;
    var parsed = null;
    try {
        parsed = JSON.parse(rawText);
    } catch (e) {
        return out;
    }
    if (!parsed || !Array.isArray(parsed.data) || !parsed.data[0] || typeof parsed.data[0] !== "object") {
        return out;
    }
    out.ok = true;
    var objects = parsed.data[0];
    var anyAdapterPowered = false;

    for (var path in objects) {
        var ifaces = objects[path];
        if (!ifaces || typeof ifaces !== "object") continue;

        var adapter = ifaces["org.bluez.Adapter1"];
        if (adapter && typeof adapter === "object") {
            out.hasAdapter = true;
            if (adapter.Powered && adapter.Powered.data === true) {
                anyAdapterPowered = true;
            }
        }

        var dev = ifaces["org.bluez.Device1"];
        if (!dev || typeof dev !== "object") continue;
        if (!dev.Connected || dev.Connected.data !== true) continue;

        var mac = normalizeMac(dev.Address ? dev.Address.data : path);
        var alias = dev.Alias && dev.Alias.data ? String(dev.Alias.data).trim() : "";
        var name = dev.Name && dev.Name.data ? String(dev.Name.data).trim() : "";
        var displayName = alias !== "" ? alias : (name !== "" ? name : (mac || "Bluetooth"));
        var iconHint = dev.Icon && dev.Icon.data ? String(dev.Icon.data) : "";

        var batIface = ifaces["org.bluez.Battery1"];
        var pct = -1;
        if (batIface && batIface.Percentage && batIface.Percentage.data !== undefined) {
            var n = Number(batIface.Percentage.data);
            if (!isNaN(n) && n >= 0 && n <= 100) pct = Math.round(n);
        }

        out.devices.push({
            id: mac || path,
            mac: mac,
            name: displayName,
            iconHint: iconHint,
            icon: deviceIcon(iconHint, displayName),
            battery: pct,
            charging: false,
            transport: "bluetooth",
            source: "bluez"
        });
    }

    if (out.hasAdapter) out.powered = anyAdapterPowered;
    return out;
}

function coarseLevelToPct(levelStr) {
    var l = String(levelStr || "").trim().toLowerCase();
    if (l === "full") return 100;
    if (l === "high") return 80;
    if (l === "normal") return 55;
    if (l === "low") return 15;
    if (l === "critical") return 5;
    return -1;
}

function parseUpowerInfo(devPath, rawText) {
    if (typeof rawText !== "string" || rawText.trim() === "") return null;
    if (/power supply:\s+yes/i.test(rawText)) return null;
    if (/present:\s+no/i.test(rawText)) return null;

    var pct = -1;
    var pctMatch = rawText.match(/percentage:\s+(\d+(?:[.,]\d+)?)\s*%/i);
    if (pctMatch) {
        var parsedPct = Math.round(parseFloat(pctMatch[1].replace(",", ".")));
        if (!isNaN(parsedPct) && parsedPct >= 0 && parsedPct <= 100) pct = parsedPct;
    }
    if (pct < 0) {
        var lvlMatch = rawText.match(/battery-level:\s+(\S+)/i);
        if (lvlMatch) pct = coarseLevelToPct(lvlMatch[1]);
    }
    if (pct < 0) return null;

    var nativeMatch = rawText.match(/native-path:\s+(.+)/i);
    var modelMatch = rawText.match(/model:\s+(.+)/i);
    var vendorMatch = rawText.match(/vendor:\s+(.+)/i);
    var serialMatch = rawText.match(/serial:\s+(.+)/i);
    var stateMatch = rawText.match(/state:\s+(.+)/i);
    var typeLineMatch = rawText.match(/^\s{2}(mouse|keyboard|headset|headphones|gaming-input|tablet|phone|speakers|touchpad|pen|media-player|battery)\s*$/m);

    var nativePath = nativeMatch ? nativeMatch[1].trim() : "";
    var model = modelMatch ? modelMatch[1].trim() : "";
    var vendor = vendorMatch ? vendorMatch[1].trim() : "";
    var serial = serialMatch ? serialMatch[1].trim() : "";
    var mac = normalizeMac(serial) || normalizeMac(devPath) || normalizeMac(nativePath);

    var name = model !== "" ? model : (vendor !== "" ? vendor : (mac || devPath.split("/").pop()));
    if (vendor !== "" && model !== "" && model.toLowerCase().indexOf(vendor.toLowerCase()) === -1 && model.length < 18) {
        name = vendor + " " + model;
    }

    var stateStr = stateMatch ? stateMatch[1].trim().toLowerCase() : "";
    var charging = stateStr === "charging" || stateStr === "pending-charge";
    var kindHint = (typeLineMatch ? typeLineMatch[1] + " " : "") + devPath + " " + nativePath;
    var transport = detectTransport(devPath, nativePath, model, vendor, serial);

    return {
        id: mac !== "" ? mac : ("upower:" + devPath.split("/").pop()),
        mac: mac,
        name: name,
        iconHint: kindHint,
        icon: deviceIcon(kindHint, name),
        battery: pct,
        charging: charging,
        transport: transport,
        source: "upower"
    };
}

function mergeDevices(bluezDevices, upowerDevices) {
    var byKey = {};
    var order = [];

    for (var i = 0; i < bluezDevices.length; i++) {
        var b = bluezDevices[i];
        var key = b.mac !== "" ? b.mac : ("name:" + b.name.toLowerCase());
        byKey[key] = {
            id: b.id,
            mac: b.mac,
            name: b.name,
            iconHint: b.iconHint,
            icon: b.icon,
            battery: b.battery,
            charging: b.charging,
            transport: b.transport || "bluetooth",
            source: b.source
        };
        order.push(key);
    }

    for (var j = 0; j < upowerDevices.length; j++) {
        var u = upowerDevices[j];
        var uKey = u.mac !== "" ? u.mac : ("id:" + u.id);
        if (byKey[uKey]) {
            if (byKey[uKey].battery < 0 && u.battery >= 0) byKey[uKey].battery = u.battery;
            if (u.charging) byKey[uKey].charging = true;
        } else {
            var matchedKey = "";
            var uLow = u.name.toLowerCase();
            for (var k = 0; k < order.length; k++) {
                var ex = byKey[order[k]];
                if (ex && ex.name.toLowerCase() === uLow) {
                    matchedKey = order[k];
                    break;
                }
            }
            if (matchedKey !== "") {
                if (byKey[matchedKey].battery < 0 && u.battery >= 0) byKey[matchedKey].battery = u.battery;
                if (u.charging) byKey[matchedKey].charging = true;
            } else {
                byKey[uKey] = u;
                order.push(uKey);
            }
        }
    }

    var merged = [];
    for (var m = 0; m < order.length; m++) {
        merged.push(byKey[order[m]]);
    }

    merged.sort(function (a, b) {
        var aHas = a.battery >= 0 ? 0 : 1;
        var bHas = b.battery >= 0 ? 0 : 1;
        if (aHas !== bHas) return aHas - bHas;
        if (aHas === 0 && a.battery !== b.battery) return a.battery - b.battery;
        return a.name.localeCompare(b.name);
    });
    return merged;
}

function shortName(name, maxLen) {
    var s = String(name || "").trim();
    var lim = Math.max(4, Number(maxLen) || 14);
    if (s.length <= lim) return s;
    return s.slice(0, lim - 1) + "…";
}
