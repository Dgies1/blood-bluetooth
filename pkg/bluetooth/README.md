# bluetooth

Bluetooth for Blood (`namespace bluetooth`): BLE (GATT) and Classic RFCOMM.

On Linux, `Session` drives BlueZ over the system D-Bus (through `pkg/dbus`), so it needs no root and works alongside `bluetoothctl` and the desktop. `Rfcomm` opens Classic `AF_BLUETOOTH` RFCOMM sockets through a two-symbol binding (`socket`, `connect`). macOS (CoreBluetooth through `pkg/objc`) and Windows have no backend yet: every call fails `Error.Unsupported` there.

## BLE

```blood
provide { std.os.Libc } {
    let bt = bluetooth.Session.open()?
    defer bt.close()

    // Scan for 5 seconds; devices come back strongest first.
    for d in bt.scan(bluetooth.ScanFilter { uuids: ["180d"] }, 5000)? { dbg(d.alias.clone()) }

    // Connect, then read, write and subscribe to characteristics.
    let dev = bluetooth.device_path(bt.adapter, bluetooth.Address.parse("AA:BB:CC:DD:EE:FF")?)
    bt.connect(dev, 30_000)?
    let level = bt.read(bt.characteristic(dev, "2a19")?.path)?          // Battery Level
    let hr = bt.characteristic(dev, "2a37")?                              // Heart Rate Measurement
    bt.subscribe(hr.path)?
    while bt.next_event(10_000)? is .Some(ev) {
        if ev is .Notification { characteristic, value } { dbg(value.clone()) }
    }
}
```

Characteristic UUIDs can be given as 16-bit (`"2a37"`, `"0x2A37"`), 32-bit, or full 128-bit forms. `Session.next_event` also reports `DeviceFound`, `DeviceChanged` (new RSSI), `Connected`, `Disconnected` and `DeviceRemoved`. `pair`, `trust`, `forget`, `disconnect`, `set_powered` and `start_scan`/`stop_scan` cover the rest of a device's life.

## Classic RFCOMM

```blood
provide { std.os.Libc, bluetooth.RfcommSys } {
    let link = bluetooth.Rfcomm.connect(bluetooth.Address.parse("00:21:13:00:AB:CD")?, 1)?
    defer link.close()
    link.write(std.bytes.of_str("AT\r\n"))?
    let reply: Vec<u8> = []
    let _ = link.read(mut reply, 2000)?
}
```

Pair the device first if it needs it (`Session.pair`). The channel must be known: serial modules such as the HC-05 use channel 1. Finding the channel through an SDP lookup is not supported yet.

## Not supported yet

GATT descriptors, reading at an offset, MTU control, acting as a peripheral (advertising or serving GATT), a pairing agent, and SDP lookup of RFCOMM channels.

See `apps/btctl` for a working command-line tool built on this package.
