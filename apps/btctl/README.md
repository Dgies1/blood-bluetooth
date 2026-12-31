# btctl

A command-line tool over `pkg/bluetooth`. Build it with `blood build btctl.main -o btctl`, then run `btctl` with no arguments for usage.

```sh
btctl adapters
btctl scan 10 auto                 # 10 s, BLE and Classic
btctl connect AA:BB:CC:DD:EE:FF    # list GATT services and characteristics
btctl read AA:BB:CC:DD:EE:FF 2a19  # Battery Level, as hex
btctl write AA:BB:CC:DD:EE:FF 6e400002-b5a3-f393-e0a9-e50e24dcca9e 68656c6c6f --no-response
btctl watch AA:BB:CC:DD:EE:FF 2a37 60
btctl forget AA:BB:CC:DD:EE:FF      # unpair
btctl rfcomm 00:21:13:00:AB:CD 1 AT
```
