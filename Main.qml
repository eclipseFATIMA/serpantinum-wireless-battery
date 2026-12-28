import QtQuick
import Quickshell.Bluetooth
import Quickshell.Services.UPower
import qs.sdk
import "BtHelpers.js" as Bt

PluginMain {
    id: root

    property var devices: []
    property bool loading: true
    property bool bluetoothOn: false
    property string errorText: ""
    property string lastUpdated: ""
    property string pinnedId: ""

    property string _devicesSig: ""
    property bool _startupSettled: false
    property var _notifiedLow: ({})
    property var _hidDevices: []
    property var _hidBatteryCache: ({})
    property bool _hidProbing: false
    property bool popupOpen: false
    property var _life: ({ alive: true })
    readonly property bool canExec: !!(plugin && plugin.permissions && plugin.permissions.has("exec"))
    readonly property bool probing: root._hidProbing
    readonly property bool hasPendingPermission: {
        for (var i = 0; i < root._hidDevices.length; i++) {
            if (root._hidDevices[i] && root._hidDevices[i].needsPermission) return true;
        }
        return false;
    }
    property bool _hasUniqueHidDevice: false
    readonly property bool hasReadableHidDevices: root._hasUniqueHidDevice

    onCanExecChanged: {
        if (!canExec && root._hidDevices.length > 0) {
            root._hidDevices = [];
            root._hidBatteryCache = ({});
            root.scheduleRebuild();
        }
    }

    function setPopupOpen(open) {
        var next = !!open;
        if (root.popupOpen !== next) {
            root.popupOpen = next;
        }
        if (next) {
            root.probeHidDevices();
        }
    }

    readonly property var btAdapter: Bluetooth ? Bluetooth.defaultAdapter : null

    readonly property var batteryDevices: {
        var out = [];
        for (var i = 0; i < root.devices.length; i++) {
            if (root.devices[i].battery >= 0) out.push(root.devices[i]);
        }
        return out;
    }

    readonly property var primaryDevice: {
        var list = root.batteryDevices.length > 0 ? root.batteryDevices : root.devices;
        if (list.length === 0) return null;
        if (root.pinnedId !== "") {
            for (var i = 0; i < list.length; i++) {
                if (list[i].id === root.pinnedId) return list[i];
            }
        }
        return list[0];
    }

    // Coalesce bursts of D-Bus property signals into a single lightweight rebuild
    Timer {
        id: rebuildTimer
        interval: 60
        repeat: false
        onTriggered: root.rebuild()
    }

    // Grace window before reporting missing UPower daemon on cold startup
    Timer {
        id: startupTimer
        interval: 2000
        repeat: false
        onTriggered: {
            root._startupSettled = true;
            root.rebuild();
        }
    }

    // Only poll periodically when a readable vendor HID device is actually present (60s),
    // or at 6s strictly while the popup is open and waiting for a udev rule to take effect.
    // Systems without vendor HID receivers never run this timer after the initial check.
    Timer {
        id: hidTimer
        running: root.canExec && (root.hasReadableHidDevices || (root.popupOpen && root.hasPendingPermission))
        interval: (root.popupOpen && root.hasPendingPermission) ? 6000 : 60000
        repeat: true
        onTriggered: root.probeHidDevices()
    }

    function probeHidDevices() {
        if (!root.canExec) {
            if (root._hidDevices.length > 0) {
                root._hidDevices = [];
                root._hidBatteryCache = ({});
                root.scheduleRebuild();
            }
            return;
        }
        if (root._hidProbing || !plugin || !plugin.path) return;
        root._hidProbing = true;
        var scriptPath = plugin.path + "/hid_battery.py";
        var guard = root._life;
        plugin.exec(["python3", scriptPath], function (code, stdout, stderr) {
            if (!guard.alive) return;
            root._hidProbing = false;
            if (code !== 0 || !stdout || stdout.trim() === "") {
                if (root._hidDevices.length > 0) {
                    root._hidDevices = [];
                    root.scheduleRebuild();
                }
                return;
            }
            var parsed = [];
            try {
                parsed = JSON.parse(stdout);
            } catch (e) {
                return;
            }
            if (!Array.isArray(parsed)) return;

            var cache = Object.assign({}, root._hidBatteryCache);
            var out = [];
            for (var i = 0; i < parsed.length; i++) {
                var d = parsed[i];
                if (!d || !d.id) continue;
                var pct = (typeof d.battery === "number" && d.battery >= 0) ? Math.max(0, Math.min(100, Math.round(d.battery))) : -1;
                var chg = !!d.charging;
                if (pct >= 0) {
                    cache[d.id] = { battery: pct, charging: chg };
                } else if (!d.needsPermission && cache[d.id]) {
                    // Preserve last reading while a 2.4 GHz mouse is asleep between broadcasts
                    pct = cache[d.id].battery;
                    chg = cache[d.id].charging;
                }
                var nm = String(d.name || "Wireless device");
                var hint = String(d.iconHint || "wireless");
                out.push({
                    id: String(d.id),
                    mac: String(d.mac || ""),
                    nativePath: String(d.nativePath || ""),
                    name: nm,
                    iconHint: hint,
                    icon: Bt.deviceIcon(hint, nm),
                    battery: pct,
                    charging: chg,
                    transport: String(d.transport || "radio"),
                    vid: String(d.vid || ""),
                    pid: String(d.pid || ""),
                    needsPermission: !!d.needsPermission,
                    source: String(d.source || "hidraw")
                });
            }
            root._hidBatteryCache = cache;
            root._hidDevices = out;
            root.scheduleRebuild();
        });
    }

    function scheduleRebuild() {
        if (!rebuildTimer.running) rebuildTimer.start();
    }

    function refresh() {
        rebuildTimer.stop();
        root.rebuild();
        root.probeHidDevices();
    }

    // Reactive listeners for Bluetooth adapter & devices (zero polling, zero subprocesses)
    Connections {
        target: Bluetooth
        function onDefaultAdapterChanged() { root.scheduleRebuild(); }
    }

    Connections {
        target: root.btAdapter
        function onEnabledChanged() { root.scheduleRebuild(); }
    }

    Repeater {
        model: (root.btAdapter && root.btAdapter.devices) ? root.btAdapter.devices : null
        delegate: Item {
            required property var modelData
            Connections {
                target: modelData
                function onConnectedChanged() { root.scheduleRebuild(); }
                function onBatteryChanged() { root.scheduleRebuild(); }
                function onBatteryAvailableChanged() { root.scheduleRebuild(); }
                function onNameChanged() { root.scheduleRebuild(); }
                function onDeviceNameChanged() { root.scheduleRebuild(); }
            }
            Component.onCompleted: root.scheduleRebuild()
            Component.onDestruction: root.scheduleRebuild()
        }
    }

    // Reactive listeners for UPower peripheral devices (2.4 GHz radio dongles, HID++, USB, BT)
    Connections {
        target: UPower ? UPower.displayDevice : null
        ignoreUnknownSignals: true
        function onReadyChanged() { root.scheduleRebuild(); }
    }

    Connections {
        target: (UPower && UPower.devices) ? UPower.devices : null
        ignoreUnknownSignals: true
        function onValuesChanged() { root.scheduleRebuild(); }
    }

    Repeater {
        model: UPower ? UPower.devices : null
        delegate: Item {
            required property var modelData
            Connections {
                target: modelData
                ignoreUnknownSignals: true
                function onReadyChanged() { root.scheduleRebuild(); }
                function onIsPresentChanged() { root.scheduleRebuild(); }
                function onPercentageChanged() { root.scheduleRebuild(); }
                function onStateChanged() { root.scheduleRebuild(); }
                function onModelChanged() { root.scheduleRebuild(); }
                function onTypeChanged() { root.scheduleRebuild(); }
                function onNativePathChanged() { root.scheduleRebuild(); }
                function onPowerSupplyChanged() { root.scheduleRebuild(); }
            }
            Component.onCompleted: root.scheduleRebuild()
            Component.onDestruction: root.scheduleRebuild()
        }
    }

    function copyText(text) {
        if (!text) return false;
        if (plugin && plugin.permissions && plugin.permissions.has("exec")) {
            plugin.exec(["wl-copy", "--", String(text)], null);
            return true;
        }
        return false;
    }

    function selectDevice(devId) {
        var id = String(devId || "");
        root.pinnedId = (root.pinnedId === id) ? "" : id;
        if (plugin) plugin.setSetting("_pinnedDeviceId", root.pinnedId);
    }

    function cycleDevice(step) {
        var list = root.batteryDevices.length > 0 ? root.batteryDevices : root.devices;
        if (list.length <= 1) return;
        var curIdx = 0;
        if (root.primaryDevice) {
            for (var i = 0; i < list.length; i++) {
                if (list[i].id === root.primaryDevice.id) { curIdx = i; break; }
            }
        }
        var delta = step >= 0 ? 1 : -1;
        var nextIdx = (curIdx + delta + list.length) % list.length;
        root.pinnedId = list[nextIdx].id;
        if (plugin) plugin.setSetting("_pinnedDeviceId", root.pinnedId);
    }

    function _checkLowNotifications(devList) {
        if (!plugin || !plugin.setting("notifyLow", true)) return;
        var low = Number(plugin.setting("lowThreshold", 20));
        if (isNaN(low) || low < 5) low = 20;

        var activeIds = {};
        var nextMap = Object.assign({}, root._notifiedLow);

        for (var i = 0; i < devList.length; i++) {
            var d = devList[i];
            activeIds[d.id] = true;
            if (d.battery < 0 || d.charging) {
                delete nextMap[d.id];
                continue;
            }
            if (d.battery <= low && !nextMap[d.id]) {
                nextMap[d.id] = true;
                var title = plugin.t("notif_low_title", "Low wireless device battery");
                var body = plugin.t("notif_low_body", "{name} is at {pct}%")
                    .replace("{name}", d.name)
                    .replace("{pct}", String(d.battery));
                plugin.notify(title, body, { icon: "battery-low" });
            } else if (d.battery >= low + 5 && nextMap[d.id]) {
                delete nextMap[d.id];
            }
        }

        for (var k in nextMap) {
            if (!activeIds[k]) delete nextMap[k];
        }
        root._notifiedLow = nextMap;
    }

    function rebuild() {
        var adapter = root.btAdapter;
        root.bluetoothOn = !!(adapter && adapter.enabled);

        // 1) Connected Bluetooth devices from Quickshell.Bluetooth
        var btDevs = [];
        if (root.bluetoothOn && adapter && adapter.devices && adapter.devices.values) {
            var rawBt = adapter.devices.values;
            for (var i = 0; i < rawBt.length; i++) {
                var bd = rawBt[i];
                if (!bd || !bd.connected) continue;
                var mac = Bt.normalizeMac(bd.address || bd.dbusPath || "");
                var nm = (bd.deviceName && String(bd.deviceName).trim() !== "")
                    ? String(bd.deviceName).trim()
                    : ((bd.name && String(bd.name).trim() !== "") ? String(bd.name).trim() : (mac || "Bluetooth"));
                var pct = bd.batteryAvailable ? Bt.normalizePercent(bd.battery) : -1;
                var iconHint = bd.icon ? String(bd.icon) : "";
                btDevs.push({
                    id: mac || String(bd.dbusPath || nm),
                    mac: mac,
                    name: nm,
                    iconHint: iconHint,
                    icon: Bt.deviceIcon(iconHint, nm),
                    battery: pct,
                    charging: false,
                    transport: "bluetooth",
                    source: "bluez"
                });
            }
        }

        // 2) Peripheral devices from Quickshell.Services.UPower (2.4 GHz radio dongles, HID++, USB, BT)
        var upDevs = [];
        var upList = (UPower && UPower.devices && UPower.devices.values) ? UPower.devices.values : [];
        var upAvailable = (UPower && UPower.displayDevice && UPower.displayDevice.ready) || upList.length > 0;

        for (var j = 0; j < upList.length; j++) {
            var ud = upList[j];
            if (!ud || !ud.ready) continue;
            if (ud.isLaptopBattery || ud.powerSupply) continue;
            if (UPower.displayDevice && ud === UPower.displayDevice) continue;
            if (ud.type === UPowerDeviceType.LinePower || ud.type === UPowerDeviceType.Ups || ud.type === UPowerDeviceType.Monitor || ud.type === UPowerDeviceType.Computer) continue;
            // Per the UPower D-Bus spec, IsPresent is ONLY valid for UPowerDeviceType.Battery;
            // peripheral devices (Mouse, Keyboard, Headset, GamingInput, etc.) report isPresent=false!
            if (ud.type === UPowerDeviceType.Battery && !ud.isPresent) continue;

            var uPct = Bt.normalizePercent(ud.percentage);
            if (uPct < 0) continue;
            // Ignore empty/disconnected radio receivers that report 0% with Unknown state
            if (uPct === 0 && ud.state === UPowerDeviceState.Unknown) continue;

            var typeName = UPowerDeviceType.toString(ud.type) || "";
            var nativePath = ud.nativePath ? String(ud.nativePath) : "";
            var iconName = ud.iconName ? String(ud.iconName) : "";
            var modelStr = ud.model ? String(ud.model).trim() : "";
            var uMac = Bt.normalizeMac(nativePath);
            var uName = modelStr !== "" ? modelStr : (typeName !== "" && typeName !== "Unknown" && typeName !== "Battery" ? typeName : (uMac || "Wireless device"));
            var charging = ud.state === UPowerDeviceState.Charging || ud.state === UPowerDeviceState.PendingCharge;
            var transport = Bt.detectTransport(nativePath, typeName, modelStr, iconName);
            var hint = typeName + " " + iconName + " " + nativePath;

            upDevs.push({
                id: uMac !== "" ? uMac : ("upower:" + (nativePath !== "" ? nativePath : uName)),
                mac: uMac,
                nativePath: nativePath,
                name: uName,
                iconHint: hint,
                icon: Bt.deviceIcon(hint, uName),
                battery: uPct,
                charging: charging,
                transport: transport,
                source: "upower"
            });
        }

        // Surface a clear error when Bluetooth is off/absent and UPower is unavailable
        if (root._startupSettled && !upAvailable && !root.bluetoothOn) {
            root.errorText = plugin ? plugin.t("err_upower_missing", "UPower is not available") : "UPower is not available";
        } else {
            root.errorText = "";
        }

        // Remove any sysfs device from _hidDevices once UPower already provides it,
        // so stale sysfs snapshots never override live UPower state (unplug / switch-off).
        var keptHid = [];
        var uniqueHid = false;
        var prunedHid = false;
        var nextCache = null;

        for (var h = 0; h < root._hidDevices.length; h++) {
            var hd = root._hidDevices[h];
            if (!hd) continue;

            var coveredByUp = false;
            if (hd.source === "sysfs") {
                for (var u2 = 0; u2 < upDevs.length; u2++) {
                    var up = upDevs[u2];
                    if ((hd.mac !== "" && up.mac === hd.mac) ||
                        Bt.sameNativePath(up.nativePath, hd.nativePath) ||
                        up.name.toLowerCase() === hd.name.toLowerCase()) {
                        coveredByUp = true;
                        break;
                    }
                }
            }

            if (coveredByUp) {
                prunedHid = true;
                if (root._hidBatteryCache[hd.id]) {
                    if (!nextCache) nextCache = Object.assign({}, root._hidBatteryCache);
                    delete nextCache[hd.id];
                }
                continue;
            }

            keptHid.push(hd);
            if (!hd.needsPermission) {
                uniqueHid = true;
            }
        }
        if (prunedHid) {
            root._hidDevices = keptHid;
            if (nextCache) root._hidBatteryCache = nextCache;
        }
        root._hasUniqueHidDevice = uniqueHid;

        var extraDevs = upDevs.concat(keptHid);
        var merged = Bt.mergeDevices(btDevs, extraDevs);
        var sig = JSON.stringify(merged);
        if (sig !== root._devicesSig) {
            root._devicesSig = sig;
            root.devices = merged;
        }
        root.loading = false;
        root.lastUpdated = Qt.formatTime(new Date(), "hh:mm:ss");
        root._checkLowNotifications(merged);
    }

    onLoaded: {
        if (plugin) {
            root.pinnedId = String(plugin.setting("_pinnedDeviceId", ""));
            plugin.log.info("Wireless devices battery plugin loaded");
        }
        startupTimer.start();
        rebuild();
        probeHidDevices();
    }

    onUnloading: {
        root._life.alive = false;
        rebuildTimer.stop();
        startupTimer.stop();
        root.popupOpen = false;
        if (plugin) plugin.log.info("Wireless devices battery plugin unloaded");
    }

    Component.onDestruction: {
        root._life.alive = false;
    }
}
