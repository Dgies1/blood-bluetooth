# dbus

A D-Bus client in pure Blood, with no C code (`namespace dbus`). It talks to the system or session bus over a Unix socket through `std.os.Libc`.

- **Wire format:** every basic and container type (`y b n q i u x t d s o g h v a{..} (..)`), alignment and padding rules, little-endian output, both byte orders on input, and the spec's limits on size and nesting.
- **Connection:** SASL `EXTERNAL` authentication (falls back to the uid in `/proc/self/status`), `Hello`, calls matched to replies by serial, error replies as `Error.Remote`, and signal subscriptions with `AddMatch`.

```blood
provide { std.os.Libc } {
    let bus = dbus.Conn.system()?
    defer bus.close()
    let names = bus.invoke(dbus.bus_method("ListNames"), [], 5000)?
    bus.add_match("type='signal',sender='org.bluez'")?
    while bus.next(1000)? is .Some(signal) { dbg(signal.member.clone()) }
}
```

Linux and macOS. Not supported yet: passing Unix file descriptors (`h` values are read, but no descriptors are attached), TCP addresses, and serving objects.
