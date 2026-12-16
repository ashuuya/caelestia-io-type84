// SPDX-License-Identifier: GPL-3.0-or-later
//
// One JSON-lines client for the daemon socket. Every page talks through here.

pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "js/design.js" as Design

Singleton {
    id: root

    readonly property string socketPath: `${Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"}/caelestia-io-type84/daemon.sock`

    property bool connected: false
    property string lastError: ""
    property var status: ({ connected: false })
    property var calibration: ({ active: false })
    property bool subscribed: false

    signal event(string name, var data)

    property int _nextId: 1
    property var _callbacks: ({})
    property var _queue: []

    function request(method, params, callback) {
        const id = root._nextId++;
        const line = JSON.stringify({ id: id, method: method, params: params || {} });
        if (callback)
            root._callbacks[id] = callback;
        if (root.connected) {
            socket.write(line + "\n");
            socket.flush();
        } else {
            root._queue.push(line);
        }
        return id;
    }

    function refresh() {
        root.request("device.refresh", {}, result => {
            if (result) {
                root.status = result;
                if (result.calibration)
                    root.calibration = result.calibration;
            }
        });
    }

    function _flush() {
        for (const line of root._queue) {
            socket.write(line + "\n");
            socket.flush();
        }
        root._queue = [];
    }

    function _handle(line) {
        let message;
        try {
            message = JSON.parse(line);
        } catch (e) {
            console.warn("daemon: bad line", line);
            return;
        }

        if (message.id !== undefined) {
            const callback = root._callbacks[message.id];
            delete root._callbacks[message.id];
            if (message.error) {
                root.lastError = message.error.message || message.error.code || "error";
                if (callback)
                    callback(null);
            } else if (callback) {
                callback(message.result);
            }
            return;
        }

        if (message.event) {
            root.event(message.event, message.data);
            if (message.event === "device" && message.data) {
                root.status = message.data;
                if (message.data.calibration)
                    root.calibration = message.data.calibration;
            }
            if (message.event === "calibration" && message.data)
                root.calibration = message.data;
        }
    }

    Socket {
        id: socket

        path: root.socketPath
        connected: false

        parser: SplitParser {
            splitMarker: "\n"
            onRead: data => root._handle(data)
        }

        onConnectionStateChanged: {
            root.connected = socket.connected;
            if (socket.connected) {
                root.lastError = "";
                if (!root.subscribed) {
                    root.subscribed = true;
                    root.request("subscribe", {});
                }
                root.refresh();
                root._flush();
            } else {
                root.subscribed = false;
                root.status = ({ connected: false });
                if (root.calibration.active)
                    root.calibration = ({ active: false });
            }
        }
        onError: error => {
            root.lastError = String(error);
        }
    }

    Timer {
        interval: Design.reconnectInterval
        running: !root.connected
        repeat: true
        onTriggered: socket.connected = true
    }

    Component.onCompleted: socket.connected = true
}
