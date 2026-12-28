import QtQuick
import qs.sdk
import "BtHelpers.js" as Bt

BarFace {
    id: root

    readonly property var mainObj: plugin ? plugin.main : null
    readonly property var themeObj: plugin ? plugin.theme : null
    readonly property int lowThresh: plugin ? Number(plugin.setting("lowThreshold", 20)) : 20
    readonly property bool showName: plugin ? !!plugin.setting("showDeviceName", false) : false
    readonly property bool showAll: plugin ? !!plugin.setting("showAllInBar", false) : false
    readonly property bool hideEmpty: plugin ? !!plugin.setting("hideWhenEmpty", false) : false
    readonly property bool isDetailed: root.variant === "detailed"

    readonly property bool btOn: root.isPreview ? true : (mainObj ? mainObj.bluetoothOn : true)
    readonly property bool isLoading: root.isPreview ? false : (mainObj ? mainObj.loading : false)
    readonly property string errMsg: root.isPreview ? "" : (mainObj ? mainObj.errorText : "")

    readonly property var allDevices: root.isPreview
        ? [
            { id: "preview-1", name: "AirPods Pro", icon: "󰋎", battery: 82, charging: false, transport: "bluetooth" },
            { id: "preview-2", name: "G Pro X Superlight", icon: "󰍽", battery: 45, charging: false, transport: "radio" }
        ]
        : (mainObj ? mainObj.devices : [])

    readonly property var batDevices: root.isPreview
        ? root.allDevices
        : (mainObj ? mainObj.batteryDevices : [])

    readonly property var primaryDev: root.isPreview
        ? root.allDevices[0]
        : (mainObj ? mainObj.primaryDevice : null)

    readonly property var barDevices: {
        var src = root.batDevices.length > 0 ? root.batDevices : (root.primaryDev ? [root.primaryDev] : []);
        if (src.length === 0) return [];
        if (root.showAll && !root.isVertical && !root.isCompact) {
            return src.slice(0, 3);
        }
        return root.primaryDev ? [root.primaryDev] : [src[0]];
    }

    function transportLabel(tr) {
        if (!plugin) return tr === "radio" ? "2.4 GHz" : (tr === "hid" ? "USB / HID" : "Bluetooth");
        if (tr === "radio") return plugin.t("tr_radio", "2.4 GHz");
        if (tr === "hid") return plugin.t("tr_hid", "USB / HID");
        return plugin.t("tr_bt", "Bluetooth");
    }

    property bool isFaceVisible: root.isPreview || !root.hideEmpty || root.allDevices.length > 0

    tooltip: {
        if (!plugin) return "";
        if (root.errMsg !== "") return root.errMsg;
        if (root.isLoading && root.allDevices.length === 0) return plugin.t("tt_loading", "Checking wireless devices…");
        if (root.allDevices.length === 0) return plugin.t("tt_no_devices", "No wireless devices connected\nMiddle click to refresh");

        var lines = [];
        for (var i = 0; i < root.allDevices.length; i++) {
            var d = root.allDevices[i];
            var tr = root.transportLabel(d.transport);
            var pctStr = d.battery >= 0
                ? (d.battery + "%" + (d.charging ? " · " + plugin.t("status_charging", "Charging") : ""))
                : plugin.t("status_no_battery", "No battery info");
            lines.push(d.icon + " " + d.name + " (" + tr + ") — " + pctStr);
        }
        lines.push("");
        lines.push(plugin.t("tt_hint", "Click for details · Scroll to switch · Middle click to refresh"));
        return lines.join("\n");
    }

    onClicked: root.togglePopup("bt-battery")
    onMiddleClicked: if (!root.isPreview && root.mainObj) root.mainObj.refresh()
    onScrolled: function (delta) {
        if (!root.isPreview && root.mainObj) root.mainObj.cycleDevice(delta > 0 ? -1 : 1);
    }

    // --- State: Empty / Error ---
    Grid {
        visible: root.barDevices.length === 0
        columns: root.isVertical ? 1 : 2
        spacing: root.s(5)
        horizontalItemAlignment: Grid.AlignHCenter
        verticalItemAlignment: Grid.AlignVCenter

        PluginIcon {
            text: root.errMsg !== "" ? "󰂲" : (root.btOn ? "󰐻" : "󰂲")
            font.pixelSize: root.s(14)
            color: root.errMsg !== ""
                ? (root.themeObj ? root.themeObj.red : "#f38ba8")
                : (root.themeObj ? root.themeObj.subtext0 : "#a6adc8")
        }

        PluginText {
            visible: !root.isCompact && !root.isVertical
            text: root.errMsg !== "" ? "!" : (root.isLoading ? "…" : "—")
            font.pixelSize: root.s(12)
            color: root.errMsg !== ""
                ? (root.themeObj ? root.themeObj.red : "#f38ba8")
                : (root.themeObj ? root.themeObj.subtext0 : "#a6adc8")
        }
    }

    // --- State: Connected Wireless Device(s) ---
    Grid {
        id: devicesGrid
        visible: root.barDevices.length > 0
        readonly property int extraCount: (!root.showAll && root.batDevices.length > 1)
            ? (root.batDevices.length - 1)
            : (root.showAll && root.batDevices.length > 3 ? (root.batDevices.length - 3) : 0)
        readonly property bool showExtra: devicesGrid.extraCount > 0 && !root.isCompact

        columns: root.isVertical ? 1 : (root.barDevices.length + (devicesGrid.showExtra ? 1 : 0))
        spacing: root.s(root.isVertical ? 4 : 8)
        horizontalItemAlignment: Grid.AlignHCenter
        verticalItemAlignment: Grid.AlignVCenter

        Repeater {
            model: root.barDevices
            Grid {
                required property var modelData
                readonly property color levelCol: Bt.batteryColor(root.themeObj, modelData.battery, modelData.charging, root.lowThresh)
                readonly property bool showBatGlyph: root.isDetailed && !root.isVertical && !root.isCompact && modelData.battery >= 0
                readonly property bool showDevLabel: (root.showName || root.isDetailed) && !root.isVertical && !root.isCompact

                columns: root.isVertical ? 1 : (1 + (showDevLabel ? 1 : 0) + (showBatGlyph ? 1 : 0) + 1)
                spacing: root.s(root.isVertical ? 2 : 4)
                horizontalItemAlignment: Grid.AlignHCenter
                verticalItemAlignment: Grid.AlignVCenter

                PluginIcon {
                    text: modelData.icon || "󰐻"
                    font.pixelSize: root.s(14)
                    color: levelCol
                }

                PluginText {
                    visible: parent.showDevLabel
                    text: Bt.shortName(modelData.name, root.showAll ? 10 : 16)
                    textFormat: Text.PlainText
                    font.pixelSize: root.s(12)
                    font.weight: Font.Medium
                    color: root.themeObj ? root.themeObj.subtext1 : "#bac2de"
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                PluginIcon {
                    visible: parent.showBatGlyph
                    text: Bt.batteryGlyph(modelData.battery, modelData.charging)
                    font.pixelSize: root.s(13)
                    color: levelCol
                }

                PluginText {
                    text: modelData.battery >= 0
                        ? (modelData.battery + "%" + (modelData.charging && !parent.showBatGlyph ? "󱐋" : ""))
                        : "—"
                    font.pixelSize: root.s(root.isVertical ? 11 : 12.5)
                    font.bold: true
                    color: levelCol
                }
            }
        }

        PluginText {
            visible: devicesGrid.showExtra
            text: "+" + devicesGrid.extraCount
            font.pixelSize: root.s(10.5)
            font.bold: true
            color: root.themeObj ? root.themeObj.subtext0 : "#a6adc8"
        }
    }
}
