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

    function scheduleRebuild() {
        if (!rebuildTimer.running) rebuildTimer.start();
    }

    function refresh() {
        rebuildTimer.stop();
        root.rebuild();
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
        function onReadyChanged() { root.scheduleRebuild(); }
    }

    Repeater {
        model: UPower ? UPower.devices : null
        delegate: Item {
            required property var modelData
            Connections {
                target: modelData
                function onReadyChanged() { root.scheduleRebuild(); }
                function onIsPresentChanged() { root.scheduleRebuild(); }
                function onPercentageChanged() { root.scheduleRebuild(); }
                function onStateChanged() { root.scheduleRebuild(); }
                function onModelChanged() { root.scheduleRebuild(); }
            }
            Component.onCompleted: root.scheduleRebuild()
            Component.onDestruction: root.scheduleRebuild()
        }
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
            if (!ud || !ud.ready || !ud.isPresent) continue;
            if (ud.isLaptopBattery || ud.powerSupply) continue;
            if (UPower.displayDevice && ud === UPower.displayDevice) continue;
            if (ud.type === UPowerDeviceType.LinePower) continue;

            var uPct = Bt.normalizePercent(ud.percentage);
            if (uPct < 0) continue;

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

        var merged = Bt.mergeDevices(btDevs, upDevs);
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
    }

    onUnloading: {
        rebuildTimer.stop();
        startupTimer.stop();
        if (plugin) plugin.log.info("Wireless devices battery plugin unloaded");
    }
}
