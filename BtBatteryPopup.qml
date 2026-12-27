import QtQuick
import qs.sdk
import qs.reusables
import "BtHelpers.js" as Bt

Popup {
    id: root

    readonly property var mainObj: plugin ? plugin.main : null
    readonly property var themeObj: plugin ? plugin.theme : null
    readonly property int lowThresh: plugin ? Number(plugin.setting("lowThreshold", 20)) : 20
    readonly property bool includeNoBat: plugin ? !!plugin.setting("includeWithoutBattery", true) : true
    readonly property bool isLoading: mainObj ? mainObj.loading : false
    readonly property bool isProbing: mainObj ? !!mainObj.probing : false
    readonly property string errMsg: mainObj ? mainObj.errorText : ""

    onShownChanged: {
        if (shown && root.mainObj) root.mainObj.probeHidDevices();
    }
    readonly property string pinnedId: mainObj ? mainObj.pinnedId : ""
    readonly property real pad: plugin ? Math.round(plugin.s(14)) : 14
    readonly property real headerH: plugin ? Math.round(plugin.s(36)) : 36
    readonly property real rowH: plugin ? Math.round(plugin.s(64)) : 64
    readonly property real rowGap: plugin ? Math.round(plugin.s(8)) : 8

    readonly property var shownDevices: {
        var all = mainObj ? mainObj.devices : [];
        if (root.includeNoBat) return all;
        return all.filter(function (d) { return d.battery >= 0; });
    }

    readonly property var blockedVids: {
        var seen = {};
        var vids = [];
        for (var i = 0; i < root.shownDevices.length; i++) {
            var d = root.shownDevices[i];
            if (d && d.needsPermission) {
                var v = (d.vid && /^[0-9a-fA-F]{4}$/.test(d.vid)) ? d.vid.toLowerCase() : "24ae";
                if (!seen[v]) {
                    seen[v] = true;
                    vids.push(v);
                }
            }
        }
        return vids;
    }

    readonly property string udevCommand: {
        if (root.blockedVids.length === 0) return "";
        var rules = [];
        for (var i = 0; i < root.blockedVids.length; i++) {
            rules.push('SUBSYSTEM=="hidraw", ATTRS{idVendor}=="' + root.blockedVids[i] + '", TAG+="uaccess"');
        }
        return "printf '%s\\n' '" + rules.join("' '") + "' | sudo tee /etc/udev/rules.d/70-wireless-hidraw.rules && sudo udevadm control --reload-rules && sudo udevadm trigger --subsystem-match=hidraw";
    }

    property bool copiedCmd: false

    Timer {
        id: copiedTimer
        interval: 2000
        repeat: false
        onTriggered: root.copiedCmd = false
    }

    TextEdit {
        id: clipFallback
        visible: false
    }

    function copyUdevCommand() {
        var cmd = root.udevCommand;
        if (cmd === "") return;
        if (!root.mainObj || !root.mainObj.copyText(cmd)) {
            clipFallback.text = cmd;
            clipFallback.selectAll();
            clipFallback.copy();
        }
        root.copiedCmd = true;
        copiedTimer.restart();
    }

    function transportLabel(tr) {
        if (!plugin) return tr === "radio" ? "2.4 GHz" : (tr === "hid" ? "USB / HID" : "Bluetooth");
        if (tr === "radio") return plugin.t("tr_radio", "2.4 GHz");
        if (tr === "hid") return plugin.t("tr_hid", "USB / HID");
        return plugin.t("tr_bt", "Bluetooth");
    }

    Rectangle {
        id: surface
        readonly property Item glassBackdropItem: bgBlur
        anchors.fill: parent
        radius: root.themeObj ? root.themeObj.borderRadius : 12
        color: {
            if (!root.themeObj) return "#1e1e2e";
            var alpha = root.themeObj.elementOpacity !== undefined ? root.themeObj.elementOpacity : 1.0;
            return Qt.rgba(root.themeObj.base.r, root.themeObj.base.g, root.themeObj.base.b, alpha);
        }
        clip: true
        border.width: 1
        border.color: root.themeObj ? Qt.rgba(root.themeObj.text.r, root.themeObj.text.g, root.themeObj.text.b, 0.10) : "#1affffff"

        WallpaperBlur {
            id: bgBlur
            z: -1
            anchors.fill: parent
            surfaceEnabled: root.shown
            radius: parent.radius
        }

        // --- Header ---
        Item {
            id: header
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: root.pad
            anchors.leftMargin: root.pad
            anchors.rightMargin: root.pad
            height: root.headerH

            PluginIcon {
                id: hdrGlyph
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: "󰐻"
                font.pixelSize: plugin ? Math.round(plugin.s(18)) : 18
                color: root.themeObj ? root.themeObj.blue : "#89b4fa"
            }

            PluginIconButton {
                id: refreshBtn
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                icon: "󰑐"
                opacity: root.isProbing ? 0.5 : 1.0
                enabled: root.mainObj !== null && !root.isProbing
                onClicked: if (root.mainObj) root.mainObj.refresh()
            }

            Item {
                anchors.left: hdrGlyph.right
                anchors.right: refreshBtn.left
                anchors.leftMargin: plugin ? Math.round(plugin.s(8)) : 8
                anchors.rightMargin: plugin ? Math.round(plugin.s(8)) : 8
                anchors.verticalCenter: parent.verticalCenter
                height: titleTxt.implicitHeight + subTxt.implicitHeight + 2

                PluginText {
                    id: titleTxt
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    text: plugin ? plugin.t("popup_title", "Batteries") : "Batteries"
                    font.pixelSize: plugin ? Math.round(plugin.s(13.5)) : 13.5
                    font.bold: true
                    elide: Text.ElideRight
                }

                PluginText {
                    id: subTxt
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    text: {
                        if (!plugin) return "";
                        if (root.errMsg !== "") return root.errMsg;
                        var cnt = root.shownDevices.length;
                        if (cnt === 0) return plugin.t("status_none_connected", "No connected devices");
                        return plugin.t("status_count", "{count} connected").replace("{count}", String(cnt));
                    }
                    font.pixelSize: plugin ? Math.round(plugin.s(11)) : 11
                    color: root.errMsg !== ""
                        ? (root.themeObj ? root.themeObj.red : "#f38ba8")
                        : (root.themeObj ? root.themeObj.subtext0 : "#a6adc8")
                    elide: Text.ElideRight
                }
            }
        }

        Rectangle {
            id: sep
            anchors.top: header.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: plugin ? Math.round(plugin.s(10)) : 10
            anchors.leftMargin: root.pad
            anchors.rightMargin: root.pad
            height: 1
            color: root.themeObj ? Qt.rgba(root.themeObj.text.r, root.themeObj.text.g, root.themeObj.text.b, 0.12) : "#22ffffff"
        }

        // --- Body (full height below divider, no footer clutter) ---
        Item {
            anchors.top: sep.bottom
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: plugin ? Math.round(plugin.s(10)) : 10
            anchors.bottomMargin: root.pad
            anchors.leftMargin: root.pad
            anchors.rightMargin: root.pad

            Item {
                anchors.centerIn: parent
                width: parent.width - (plugin ? Math.round(plugin.s(12)) : 12)
                height: emptyIcon.implicitHeight + emptyMsg.implicitHeight + (plugin ? Math.round(plugin.s(8)) : 8)
                visible: root.shownDevices.length === 0

                PluginIcon {
                    id: emptyIcon
                    anchors.top: parent.top
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.errMsg !== "" ? "󰀦" : "󰐻"
                    font.pixelSize: plugin ? Math.round(plugin.s(28)) : 28
                    color: root.errMsg !== ""
                        ? (root.themeObj ? root.themeObj.red : "#f38ba8")
                        : (root.themeObj ? root.themeObj.subtext0 : "#a6adc8")
                }

                PluginText {
                    id: emptyMsg
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: {
                        if (!plugin) return "";
                        if (root.errMsg !== "") return root.errMsg;
                        if (root.isLoading) return plugin.t("tt_loading", "Checking wireless devices…");
                        return plugin.t("empty_no_devices", "Connect a Bluetooth, 2.4 GHz radio dongle, or wireless HID device to see its battery here.");
                    }
                    font.pixelSize: plugin ? Math.round(plugin.s(12)) : 12
                    color: root.errMsg !== ""
                        ? (root.themeObj ? root.themeObj.red : "#f38ba8")
                        : (root.themeObj ? root.themeObj.subtext1 : "#bac2de")
                }
            }

            ListView {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: udevCard.visible ? udevCard.top : parent.bottom
                anchors.bottomMargin: udevCard.visible ? (plugin ? Math.round(plugin.s(8)) : 8) : 0
                visible: root.shownDevices.length > 0
                clip: true
                spacing: root.rowGap
                boundsBehavior: Flickable.StopAtBounds
                model: root.shownDevices

                delegate: Rectangle {
                    required property var modelData
                    readonly property bool isPinned: root.pinnedId === modelData.id
                    readonly property color levelCol: Bt.batteryColor(root.themeObj, modelData.battery, modelData.charging, root.lowThresh)

                    width: ListView.view.width
                    height: modelData.battery >= 0 ? root.rowH : Math.round(root.rowH * 0.82)
                    radius: root.themeObj ? Math.max(6, Math.min(12, root.themeObj.borderRadius)) : 8
                    color: {
                        if (!root.themeObj) return "#313244";
                        if (isPinned) return Qt.rgba(root.themeObj.blue.r, root.themeObj.blue.g, root.themeObj.blue.b, 0.16);
                        return rowArea.containsMouse ? root.themeObj.surface1 : Qt.rgba(root.themeObj.surface1.r, root.themeObj.surface1.g, root.themeObj.surface1.b, 0.55);
                    }
                    border.width: isPinned ? 1 : 0
                    border.color: root.themeObj ? Qt.rgba(root.themeObj.blue.r, root.themeObj.blue.g, root.themeObj.blue.b, 0.55) : "#89b4fa"

                    PluginIcon {
                        id: devIcon
                        anchors.left: parent.left
                        anchors.leftMargin: plugin ? Math.round(plugin.s(10)) : 10
                        anchors.top: parent.top
                        anchors.topMargin: plugin ? Math.round(plugin.s(11)) : 11
                        text: modelData.icon || "󰐻"
                        font.pixelSize: plugin ? Math.round(plugin.s(18)) : 18
                        color: levelCol
                    }

                    PluginText {
                        id: pctTxt
                        anchors.right: parent.right
                        anchors.rightMargin: plugin ? Math.round(plugin.s(10)) : 10
                        anchors.verticalCenter: devIcon.verticalCenter
                        text: modelData.battery >= 0 ? (modelData.battery + "%") : "—"
                        font.pixelSize: plugin ? Math.round(plugin.s(13)) : 13
                        font.bold: true
                        color: levelCol
                    }

                    PluginIcon {
                        id: batIcon
                        visible: modelData.battery >= 0
                        anchors.right: pctTxt.left
                        anchors.rightMargin: plugin ? Math.round(plugin.s(4)) : 4
                        anchors.verticalCenter: devIcon.verticalCenter
                        text: Bt.batteryGlyph(modelData.battery, modelData.charging)
                        font.pixelSize: plugin ? Math.round(plugin.s(14)) : 14
                        color: levelCol
                    }

                    PluginText {
                        id: nameTxt
                        anchors.left: devIcon.right
                        anchors.leftMargin: plugin ? Math.round(plugin.s(8)) : 8
                        anchors.right: batIcon.visible ? batIcon.left : pctTxt.left
                        anchors.rightMargin: plugin ? Math.round(plugin.s(8)) : 8
                        anchors.top: parent.top
                        anchors.topMargin: plugin ? Math.round(plugin.s(8)) : 8
                        text: (isPinned ? "󰐃 " : "") + modelData.name
                        font.pixelSize: plugin ? Math.round(plugin.s(12.5)) : 12.5
                        font.bold: true
                        elide: Text.ElideRight
                    }

                    PluginText {
                        anchors.left: nameTxt.left
                        anchors.right: nameTxt.right
                        anchors.top: nameTxt.bottom
                        anchors.topMargin: 1
                        text: {
                            var tr = root.transportLabel(modelData.transport);
                            if (modelData.needsPermission) return tr + " · " + (plugin ? plugin.t("status_need_udev", "Needs hidraw access") : "Needs hidraw access");
                            if (modelData.charging) return tr + " · " + (plugin ? plugin.t("status_charging", "Charging") : "Charging");
                            if (modelData.battery < 0) return tr + " · " + (plugin ? plugin.t("status_no_battery", "No battery info") : "No battery info");
                            return modelData.mac !== "" ? (tr + " · " + modelData.mac) : tr;
                        }
                        font.pixelSize: plugin ? Math.round(plugin.s(10.5)) : 10.5
                        color: modelData.needsPermission
                            ? (root.themeObj ? root.themeObj.peach : "#fab387")
                            : (root.themeObj ? root.themeObj.subtext0 : "#a6adc8")
                        elide: Text.ElideRight
                    }

                    Rectangle {
                        visible: modelData.battery >= 0
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.leftMargin: plugin ? Math.round(plugin.s(10)) : 10
                        anchors.rightMargin: plugin ? Math.round(plugin.s(10)) : 10
                        anchors.bottomMargin: plugin ? Math.round(plugin.s(9)) : 9
                        height: plugin ? Math.round(plugin.s(5)) : 5
                        radius: height / 2
                        color: root.themeObj ? Qt.rgba(root.themeObj.text.r, root.themeObj.text.g, root.themeObj.text.b, 0.12) : "#22ffffff"

                        Rectangle {
                            width: Math.max(height, parent.width * Math.max(0, Math.min(1, modelData.battery / 100.0)))
                            height: parent.height
                            radius: height / 2
                            color: levelCol
                        }
                    }

                    MouseArea {
                        id: rowArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.mainObj) root.mainObj.selectDevice(modelData.id)
                    }
                }
            }

            // Helpful udev command card shown automatically whenever a 2.4 GHz hidraw receiver lacks read access
            Rectangle {
                id: udevCard
                visible: root.udevCommand !== ""
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: udevCol.implicitHeight + (plugin ? Math.round(plugin.s(18)) : 18)
                radius: root.themeObj ? Math.max(6, Math.min(12, root.themeObj.borderRadius)) : 8
                color: root.themeObj ? Qt.rgba(root.themeObj.peach.r, root.themeObj.peach.g, root.themeObj.peach.b, 0.12) : "#22fab387"
                border.width: 1
                border.color: root.themeObj ? Qt.rgba(root.themeObj.peach.r, root.themeObj.peach.g, root.themeObj.peach.b, 0.35) : "#55fab387"

                Column {
                    id: udevCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: plugin ? Math.round(plugin.s(10)) : 10
                    anchors.rightMargin: plugin ? Math.round(plugin.s(10)) : 10
                    spacing: plugin ? Math.round(plugin.s(6)) : 6

                    Item {
                        width: parent.width
                        height: Math.max(udevTitle.implicitHeight, copyBtn.height)

                        PluginText {
                            id: udevTitle
                            anchors.left: parent.left
                            anchors.right: copyBtn.left
                            anchors.rightMargin: plugin ? Math.round(plugin.s(6)) : 6
                            anchors.verticalCenter: parent.verticalCenter
                            wrapMode: Text.WordWrap
                            text: plugin ? plugin.t("udev_help_title", "Run once in terminal to enable battery reading:") : "Run once in terminal to enable battery reading:"
                            font.pixelSize: plugin ? Math.round(plugin.s(10.5)) : 10.5
                            font.weight: Font.Medium
                            color: root.themeObj ? root.themeObj.peach : "#fab387"
                        }

                        Rectangle {
                            id: copyBtn
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width: copyRow.implicitWidth + (plugin ? Math.round(plugin.s(14)) : 14)
                            height: plugin ? Math.round(plugin.s(24)) : 24
                            radius: root.themeObj ? Math.max(5, Math.min(8, root.themeObj.borderRadius - 4)) : 6
                            color: {
                                if (!root.themeObj) return "#45475a";
                                if (root.copiedCmd) return Qt.rgba(root.themeObj.green.r, root.themeObj.green.g, root.themeObj.green.b, 0.24);
                                return copyArea.containsMouse ? root.themeObj.surface2 : root.themeObj.surface1;
                            }

                            Row {
                                id: copyRow
                                anchors.centerIn: parent
                                spacing: plugin ? Math.round(plugin.s(4)) : 4

                                PluginIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.copiedCmd ? "󰄬" : "󰆏"
                                    font.pixelSize: plugin ? Math.round(plugin.s(11)) : 11
                                    color: root.copiedCmd
                                        ? (root.themeObj ? root.themeObj.green : "#a6e3a1")
                                        : (root.themeObj ? root.themeObj.text : "#cdd6f4")
                                }

                                PluginText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.copiedCmd
                                        ? (plugin ? plugin.t("btn_copied", "Copied") : "Copied")
                                        : (plugin ? plugin.t("btn_copy", "Copy") : "Copy")
                                    font.pixelSize: plugin ? Math.round(plugin.s(10.5)) : 10.5
                                    font.weight: Font.Medium
                                    color: root.copiedCmd
                                        ? (root.themeObj ? root.themeObj.green : "#a6e3a1")
                                        : (root.themeObj ? root.themeObj.text : "#cdd6f4")
                                }
                            }

                            MouseArea {
                                id: copyArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.copyUdevCommand()
                            }
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: cmdTxt.implicitHeight + (plugin ? Math.round(plugin.s(10)) : 10)
                        radius: plugin ? Math.round(plugin.s(6)) : 6
                        color: root.themeObj ? Qt.rgba(root.themeObj.crust.r, root.themeObj.crust.g, root.themeObj.crust.b, 0.65) : "#aa11111b"

                        Text {
                            id: cmdTxt
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: plugin ? Math.round(plugin.s(7)) : 7
                            anchors.rightMargin: plugin ? Math.round(plugin.s(7)) : 7
                            text: root.udevCommand
                            font.family: "monospace"
                            font.pixelSize: plugin ? Math.round(plugin.s(9.5)) : 9.5
                            color: root.themeObj ? root.themeObj.text : "#cdd6f4"
                            wrapMode: Text.WrapAnywhere
                        }
                    }
                }
            }
        }
    }
}
