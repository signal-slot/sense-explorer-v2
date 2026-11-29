// SPDX-License-Identifier: BSD-3-Clause
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

// Zephyr and Qt versions, CPU load, malloc heap use and the network interfaces, updated
// once per second.
// A value that cannot be read shows "--". The fourth page of the left/right cycle.
Item {
    id: root
    required property var backend

    readonly property real mib: 1024 * 1024
    readonly property bool memOk: backend.memValid && backend.memTotal > 0

    ColumnLayout {
        anchors.fill: parent
        spacing: Theme.gap

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.gap
            SensorCard {
                Layout.fillWidth: true
                Layout.preferredHeight: 104
                title: "CPU load"; unit: "%"; decimals: 0
                value: root.backend.cpuLoad; valid: root.backend.cpuValid
                note: "Average of all CPU cores"
            }
            SensorCard {
                Layout.fillWidth: true
                Layout.preferredHeight: 104
                title: "Memory (malloc heap)"; unit: "%"; decimals: 1
                value: root.memOk ? 100 * root.backend.memAllocated / root.backend.memTotal : 0
                valid: root.memOk
                note: root.memOk
                    ? (root.backend.memAllocated / root.mib).toFixed(1) + " of "
                      + (root.backend.memTotal / root.mib).toFixed(1) + " MiB, peak "
                      + (root.backend.memPeak / root.mib).toFixed(1) + " MiB"
                    : ""
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: versions.implicitHeight + 20
            radius: 8
            color: Theme.card
            Column {
                id: versions
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 10
                spacing: 6
                Text {
                    text: "Versions"
                    font.pixelSize: Theme.fontLabel
                    color: Theme.dim
                }
                Text {
                    text: "Zephyr  " + (root.backend.zephyrVersion.length > 0 ? root.backend.zephyrVersion : "--")
                    font.pixelSize: Theme.fontBody
                    color: Theme.text
                }
                Text {
                    text: "Qt  " + (root.backend.qtVersion.length > 0 ? root.backend.qtVersion : "--")
                    font.pixelSize: Theme.fontBody
                    color: Theme.text
                }
            }
        }

        // The rest of the page; with more interfaces or addresses than fit, the list scrolls
        // (drag), and long lines are elided.
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 8
            color: Theme.card
            Flickable {
                id: networkFlick
                anchors.fill: parent
                anchors.margins: 10
                contentHeight: network.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                Column {
                    id: network
                    width: parent.width
                    spacing: 6
                    Text {
                        text: "Network"
                        font.pixelSize: Theme.fontLabel
                        color: Theme.dim
                    }
                    Text {
                        visible: !root.backend.networkAvailable || root.backend.networkInterfaces.length === 0
                        text: root.backend.networkAvailable ? "No interface" : "Not in this build"
                        font.pixelSize: Theme.fontBody
                        color: Theme.dim
                    }
                    Repeater {
                        model: root.backend.networkAvailable ? root.backend.networkInterfaces : []
                        delegate: Column {
                            id: iface
                            required property var modelData
                            readonly property bool linkUp: modelData.up && modelData.running
                            width: network.width
                            spacing: 2
                            Text {
                                width: iface.width
                                elide: Text.ElideRight
                                text: iface.modelData.name + "  " + iface.modelData.type + "  "
                                      + (iface.linkUp ? "up" : (iface.modelData.up ? "no link" : "down"))
                                font.pixelSize: Theme.fontBody
                                color: iface.linkUp ? Theme.ok : Theme.warn
                            }
                            Text {
                                visible: iface.modelData.addresses.length === 0
                                text: "No address yet"
                                font.pixelSize: Theme.fontBody
                                color: Theme.dim
                            }
                            Repeater {
                                model: iface.modelData.addresses
                                delegate: Text {
                                    required property string modelData
                                    width: iface.width
                                    elide: Text.ElideRight
                                    text: modelData
                                    font.pixelSize: Theme.fontBody
                                    color: Theme.text
                                }
                            }
                            Text {
                                visible: iface.modelData.mac.length > 0
                                text: "MAC  " + iface.modelData.mac
                                font.pixelSize: Theme.fontLabel
                                color: Theme.dim
                            }
                        }
                    }
                }
            }
            // Shows that the list goes on when it does not fit.
            Rectangle {
                visible: networkFlick.contentHeight > networkFlick.height
                anchors.right: parent.right
                anchors.rightMargin: 3
                y: networkFlick.y + networkFlick.visibleArea.yPosition * networkFlick.height
                width: 4
                height: networkFlick.visibleArea.heightRatio * networkFlick.height
                radius: 2
                color: Theme.dim
            }
        }
    }
}
