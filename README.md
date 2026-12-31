# Bluetooth for Blood

Bluetooth support for the [Blood](https://github.com/anomalyco/blood) language, laid out like Blood's own `pkg/` tree so it can be contributed upstream:

- [`pkg/dbus`](pkg/dbus): a pure-Blood D-Bus client
- [`pkg/bluetooth`](pkg/bluetooth): BLE scanning, connecting and GATT read/write/notify through BlueZ, plus Classic RFCOMM sockets
- [`apps/btctl`](apps/btctl): a command-line tool built on both

Linux only for now; the API leaves room for macOS and Windows backends.

## What it looks like

```text
$ btctl scan 5
scanning /org/bluez/hci0 for 5 s...
C1:2A:3B:4C:5D:6E  -51 dBm  Lantern Speaker  [ae00 ffc0]
7A:11:22:33:44:55  -66 dBm  7A-11-22-33-44-55  [fef3]
D0:9E:8F:7A:6B:5C  -72 dBm  HR Strap  [180d 180f]
3 device(s)

$ btctl connect C1:2A:3B:4C:5D:6E
service 0000ae00-0000-1000-8000-00805f9b34fb (0xae00)
  char 0000ae05-0000-1000-8000-00805f9b34fb  [read, notify]
  char 0000ae01-0000-1000-8000-00805f9b34fb  [write-without-response, write]
```

The same in Blood:

```blood
provide { std.os.Libc } {
    let bt = bluetooth.Session.open()?
    defer bt.close()
    let dev = bt.find("D0:9E:8F:7A:6B:5C", 15_000)?
    bt.connect(dev.path, 30_000)?
    bt.subscribe(bt.characteristic(dev.path, "2a37")?.path)?   // heart rate
    while bt.next_event(10_000)? is .Some(ev) {
        if ev is .Notification { value, .. } { dbg(value.clone()) }
    }
}
```

## Status

Pre-alpha, like Blood itself. Tested on real hardware: scanning, finding, connecting, GATT discovery, subscribing, pairing, trusting and forgetting. Reading, writing and notification payloads are unit-tested but not yet tried on a device that answers. Bug reports and device reports are welcome.

## Develop

You need [Blood](https://github.com/anomalyco/blood) 0.0.28 and Clang 16 or newer (`BLOOD_CC` can point at a Clang that isn't on `PATH`).

```sh
blood test pkg/dbus pkg/bluetooth apps/btctl
blood check && blood lint
blood build btctl.main -o btctl && ./btctl scan
```

The live tests talk to the system bus and the first Bluetooth adapter, and skip themselves when either is missing.
