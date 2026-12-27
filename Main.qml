import QtQuick
import qs.sdk
import "BtHelpers.js" as Bt

PluginMain {
    id: root

    property var devices: []
    property bool loading: true
    property bool bluetoothOn: true
    property string errorText: ""
    property string lastUpdated: ""
    property string pinnedId: ""

    property bool _refreshing: false
    property bool _pendingRefresh: false
    property bool _loggedExecError: false
    property string _devicesSig: ""
    property real _lastRefreshMs: 0
    property var _notifiedLow: ({})

    readonly property bool hasExecPerm: !!(plugin && plugin.permissions && plugin.permissions.has("exec"))
    readonly property bool networkBtOn: (plugin && plugin.network) ? !!plugin.network.bluetoothEnabled : root.bluetoothOn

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

    readonly property int pollMs: {
        var sec = plugin ? Number(plugin.setting("refreshInterval", 15)) : 15;
        if (isNaN(sec) || sec < 5) sec = 15;
        if (sec > 120) sec = 120;
        return Math.round(sec * 1000);
    }

    onNetworkBtOnChanged: {
        root.bluetoothOn = root.networkBtOn;
        // Always refresh so 2.4 GHz / USB wireless devices remain visible even if Bluetooth is toggled off
        root.refresh(true);
    }

    onHasExecPermChanged: {
        if (root.hasExecPerm) {
            root._loggedExecError = false;
            root.refresh(true);
        } else {
            root.loading = false;
            if (root._devicesSig !== "[]") {
                root._devicesSig = "[]";
                root.devices = [];
            }
            root.errorText = plugin ? plugin.t("err_exec_perm", "Enable 'Run commands' permission") : "Enable 'Run commands' permission";
        }
    }

    // Runs regardless of Bluetooth state so 2.4 GHz radio / USB dongles stay up to date
    Timer {
        id: pollTimer
        interval: root.pollMs
        running: root.hasExecPerm
        repeat: true
        triggeredOnStart: false
        onTriggered: root.refresh(false)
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

    function refresh(force) {
        if (!plugin) return;
        if (!root.hasExecPerm) {
            root.loading = false;
            root.errorText = plugin.t("err_exec_perm", "Enable 'Run commands' permission");
            return;
        }

        var nowMs = Date.now();
        if (!force && root._lastRefreshMs > 0 && (nowMs - root._lastRefreshMs) < 3500) {
            return;
        }

        if (root._refreshing) {
            root._pendingRefresh = true;
            return;
        }

        root._refreshing = true;
        root._pendingRefresh = false;

        var bluezDone = false;
        var upowerDone = false;
        var upowerOk = false;
        var bluezRes = { ok: false, powered: root.networkBtOn, hasAdapter: false, devices: [] };
        var upowerDevs = [];

        function finishIfReady() {
            if (!bluezDone || !upowerDone) return;
            root._refreshing = false;
            root.loading = false;
            root._lastRefreshMs = Date.now();

            if (!bluezRes.ok && !upowerOk) {
                root.errorText = plugin ? plugin.t("err_query_failed", "Could not read wireless device batteries") : "Could not read wireless device batteries";
                if (!root._loggedExecError && plugin) {
                    root._loggedExecError = true;
                    plugin.log.warn("Failed to query BlueZ and UPower");
                }
            } else {
                root.errorText = "";
                root._loggedExecError = false;
            }

            if (bluezRes.hasAdapter) {
                root.bluetoothOn = bluezRes.powered;
            } else if (plugin && plugin.network) {
                root.bluetoothOn = !!plugin.network.bluetoothEnabled;
            }

            var btList = root.bluetoothOn ? bluezRes.devices : [];
            var merged = Bt.mergeDevices(btList, upowerDevs);
            var sig = JSON.stringify(merged);
            if (sig !== root._devicesSig) {
                root._devicesSig = sig;
                root.devices = merged;
            }
            root.lastUpdated = Qt.formatTime(new Date(), "hh:mm:ss");
            root._checkLowNotifications(merged);

            if (root._pendingRefresh) {
                root._pendingRefresh = false;
                Qt.callLater(function () { root.refresh(true); });
            }
        }

        // 1) BlueZ D-Bus (Bluetooth Classic & LE devices)
        if (plugin.network && !plugin.network.bluetoothEnabled) {
            bluezRes.ok = true;
            bluezRes.powered = false;
            bluezDone = true;
        } else {
            var ok1 = plugin.exec(
                ["busctl", "--system", "--json=short", "call", "org.bluez", "/", "org.freedesktop.DBus.ObjectManager", "GetManagedObjects"],
                function (code, stdout, stderr) {
                    if (code === 0 && stdout) {
                        bluezRes = Bt.parseBluezJson(stdout);
                    }
                    bluezDone = true;
                    finishIfReady();
                }
            );
            if (!ok1) bluezDone = true;
        }

        // 2) UPower per-peripheral query (2.4 GHz radio dongles, HID++, Logitech Unifying/Bolt/Lightspeed, Razer, SteelSeries, gamepads, wireless headsets, USB HID)
        var ok2 = plugin.exec(
            ["upower", "-e"],
            function (code, stdout, stderr) {
                if (code !== 0 || !stdout) {
                    upowerDone = true;
                    finishIfReady();
                    return;
                }
                upowerOk = true;
                var lines = stdout.split(/\r?\n/);
                var paths = [];
                for (var i = 0; i < lines.length; i++) {
                    var p = lines[i].trim();
                    if (Bt.isPeripheralUpowerPath(p)) paths.push(p);
                }
                if (paths.length === 0) {
                    upowerDone = true;
                    finishIfReady();
                    return;
                }

                var remaining = paths.length;
                for (var j = 0; j < paths.length; j++) {
                    (function (devPath) {
                        var started = plugin.exec(
                            ["upower", "-i", devPath],
                            function (c2, out2, err2) {
                                if (c2 === 0 && out2) {
                                    var parsed = Bt.parseUpowerInfo(devPath, out2);
                                    if (parsed) upowerDevs.push(parsed);
                                }
                                remaining--;
                                if (remaining <= 0) {
                                    upowerDone = true;
                                    finishIfReady();
                                }
                            }
                        );
                        if (!started) {
                            remaining--;
                            if (remaining <= 0) {
                                upowerDone = true;
                                finishIfReady();
                            }
                        }
                    })(paths[j]);
                }
            }
        );
        if (!ok2) upowerDone = true;

        if (bluezDone && upowerDone) finishIfReady();
    }

    onLoaded: {
        if (plugin) {
            root.pinnedId = String(plugin.setting("_pinnedDeviceId", ""));
            plugin.log.info("Wireless Devices Battery plugin loaded");
        }
        refresh(true);
    }

    onUnloading: {
        pollTimer.stop();
        if (plugin) plugin.log.info("Wireless Devices Battery plugin unloaded");
    }
}
