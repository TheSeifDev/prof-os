import QtQuick 2.15
import QtQuick.Controls 2.15

Item {
    id: page
    anchors.fill: parent
    implicitWidth: 900
    implicitHeight: 560

    Rectangle {
        anchors.fill: parent
        color: "#0B0E14"
        radius: 18
        border.width: 1
        border.color: "#263142"

        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: 17
            color: "#12161F"
            opacity: 0.96
        }

        Image {
            id: logo
            anchors {
                top: parent.top
                topMargin: 54
                horizontalCenter: parent.horizontalCenter
            }
            source: "logo.png"
            sourceSize.width: 180
            sourceSize.height: 180
            fillMode: Image.PreserveAspectFit
            smooth: true
        }

        Column {
            anchors {
                top: logo.bottom
                topMargin: 22
                left: parent.left
                right: parent.right
                leftMargin: 80
                rightMargin: 80
            }
            spacing: 16

            Label {
                width: parent.width
                text: "PROF OS v2"
                color: "#F1F5F9"
                font.pixelSize: 34
                font.weight: Font.DemiBold
                horizontalAlignment: Text.AlignHCenter
            }

            Label {
                width: parent.width
                text: "A focused engineering workspace for software, AI, hardware, and security work."
                color: "#94A3B8"
                font.pixelSize: 17
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignHCenter
            }
        }

        Rectangle {
            anchors {
                left: parent.left
                right: parent.right
                bottom: parent.bottom
                leftMargin: 80
                rightMargin: 80
                bottomMargin: 54
            }
            height: 1
            color: "#FFFFFF"
            opacity: 0.09
        }

        Label {
            anchors {
                bottom: parent.bottom
                horizontalCenter: parent.horizontalCenter
                bottomMargin: 24
            }
            text: "Dark glass edition | Secure by design"
            color: "#38BDF8"
            font.pixelSize: 13
        }
    }
}
