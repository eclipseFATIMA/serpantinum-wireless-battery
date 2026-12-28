.pragma library

function normalizeMac(raw) {
    if (!raw) return "";
    var s = String(raw).trim().toUpperCase().replace(/[-_]/g, ":");
    var m = s.match(/([0-9A-F]{2}(?::[0-9A-F]{2}){5})/);
    return m ? m[1] : "";
}

function nativePathBasename(p) {
    var s = String(p || "").trim().replace(/\/+$/, "");
    if (s === "") return "";
    var idx = s.lastIndexOf("/");
    return (idx >= 0 ? s.slice(idx + 1) : s).toLowerCase();
}

function sameNativePath(a, b) {
    var ba = nativePathBasename(a);
    var bb = nativePathBasename(b);
    return ba !== "" && bb !== "" && ba === bb;
}

function detectTransport(nativePath, typeHint, model, iconName) {
    var hay = (String(nativePath || "") + " " + String(typeHint || "") + " " + String(model || "") + " " + String(iconName || "")).toLowerCase();
    if (/dev_[0-9a-f_]{17}|bluez|bluetooth/.test(hay)) {
        return "bluetooth";
    }
    if (/hidpp|unifying|bolt|lightspeed|2\.4|dongle|receiver|wireless|rf|slipstream|razer|steelseries|hyperx|corsair|logitech|keychron|glorious|pulsar|lamzu|finalmouse|attack shark|vxe|vgn|atk|ajazz|darmoshark|mchose|zaopin|kysona|scyrox|incott|delux|dareu|rapoo|wacom|hid-/.test(hay)) {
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
    if (hint.indexOf("mouse") !== -1 || hint.indexOf("touchpad") !== -1 || nm.indexOf("mouse") !== -1 || nm.indexOf("rapoo") !== -1 || nm.indexOf("mx master") !== -1 || nm.indexOf("mx anywhere") !== -1 || nm.indexOf("superlight") !== -1 || nm.indexOf("g pro") !== -1 || nm.indexOf("deathadder") !== -1 || nm.indexOf("viper") !== -1 || nm.indexOf("basilisk") !== -1 || nm.indexOf("aerox") !== -1 || nm.indexOf("trackpad") !== -1 || nm.indexOf("attack shark") !== -1 || nm.indexOf("vxe") !== -1 || nm.indexOf("vgn") !== -1 || nm.indexOf("ajazz") !== -1 || nm.indexOf("darmoshark") !== -1 || nm.indexOf("lamzu") !== -1 || nm.indexOf("pulsar") !== -1 || nm.indexOf("mchose") !== -1 || nm.indexOf("zaopin") !== -1 || nm.indexOf("kysona") !== -1 || nm.indexOf("scyrox") !== -1 || nm.indexOf("incott") !== -1 || nm.indexOf("delux") !== -1 || nm.indexOf("glorious") !== -1) {
        return "󰍽";
    }
    if (hint.indexOf("keyboard") !== -1 || nm.indexOf("keyboard") !== -1 || nm.indexOf("keychron") !== -1 || nm.indexOf("kbd") !== -1 || nm.indexOf("mx keys") !== -1 || nm.indexOf("nuphy") !== -1 || nm.indexOf("wooting") !== -1 || nm.indexOf("aula") !== -1 || nm.indexOf("epomaker") !== -1 || nm.indexOf("akko") !== -1 || nm.indexOf("royal kludge") !== -1) {
        return "󰌌";
    }
    if (hint.indexOf("gaming") !== -1 || hint.indexOf("joystick") !== -1 || hint.indexOf("controller") !== -1 || nm.indexOf("controller") !== -1 || nm.indexOf("dualsense") !== -1 || nm.indexOf("dualshock") !== -1 || nm.indexOf("xbox") !== -1 || nm.indexOf("gamepad") !== -1 || nm.indexOf("8bitdo") !== -1) {
        return "󰊗";
    }
    if (hint.indexOf("phone") !== -1 || nm.indexOf("iphone") !== -1 || nm.indexOf("pixel") !== -1 || nm.indexOf("galaxy") !== -1 || nm.indexOf("phone") !== -1) {
        return "󰏲";
    }
    if (hint.indexOf("watch") !== -1 || hint.indexOf("wearable") !== -1 || nm.indexOf("watch") !== -1 || nm.indexOf("band") !== -1) {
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
    if (!theme) return "#89b4fa";
    var p = Number(pct);
    var low = Math.max(5, Math.min(50, Number(lowThreshold) || 20));
    if (isNaN(p) || p < 0) return theme.subtext0;
    if (charging) return theme.green;
    if (p <= Math.max(5, Math.floor(low * 0.55))) return theme.red;
    if (p <= low) return theme.peach;
    return theme.blue;
}

function normalizePercent(raw) {
    var n = Number(raw);
    if (isNaN(n) || n < 0) return -1;
    var pct = n <= 1.0001 ? Math.round(n * 100) : Math.round(n);
    return Math.max(0, Math.min(100, pct));
}

function mergeDevices(btDevices, upowerDevices) {
    var byKey = {};
    var order = [];

    for (var i = 0; i < btDevices.length; i++) {
        var b = btDevices[i];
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
            vid: b.vid || "",
            pid: b.pid || "",
            needsPermission: !!b.needsPermission,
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
                if (!ex) continue;
                if (sameNativePath(ex.nativePath, u.nativePath) ||
                    ex.name.toLowerCase() === uLow) {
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
