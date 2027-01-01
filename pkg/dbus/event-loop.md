# Poll-driven connections

`Conn.borrow_fd()` exposes a scoped, non-owning socket descriptor for an external
`poll`/`epoll` loop. `Conn.receive(timeout_ms)` receives any message, including
method returns and errors. `Conn.try_receive()` is its zero-timeout counterpart:
it checks buffered messages first, then performs at most one nonblocking read of
64 KiB. Partial headers and bodies survive between calls. An idle socket returns
`None`; peer shutdown fails `Error.Closed`.

The existing `call`, `invoke`, and `next` APIs remain available. `next` filters out
returns/errors; use `receive` when matching replies to serials from `send`.
A zero timeout now also reads data waiting on the socket, rather than only
checking the connection's existing receive buffer.

## Waiting alongside application descriptors

Drain messages **before sleeping**, including after synchronous calls. A call may
have queued signals, and one socket read may contain several complete messages.
Those messages need not leave the OS descriptor readable. `None` can also mean
that a frame is still incomplete: watch the descriptor for the remaining bytes.

Use a dispatch budget so a busy bus cannot starve the application's other input.
When the budget is exhausted, use a zero poll timeout on that iteration, because
more work may already be buffered in Blood.

```blood
namespace example

pub fn main() fails { dbus.Error, std.os.Errno } {
    provide { std.os.Libc, std.sys.SystemEnv } {
        let bus = dbus.Conn.system(dbus.Limits {
            max_message_bytes: 1_048_576,
            max_queued_messages: 256,
            max_queued_bytes: 4_194_304,
        })?
        defer bus.close()
        bus.add_match("type='signal',sender='org.freedesktop.UDisks2'")?
        bus.add_match("type='signal',sender='org.freedesktop.DBus',interface='org.freedesktop.DBus',member='NameOwnerChanged',arg0='org.freedesktop.UDisks2'")?
        loop {
            let handled: u64 = 0
            while handled < 64 {
                let .Some(message) = bus.try_receive()? else { break }
                // Handle or coalesce signals; match async replies using message.reply_serial.
                let _ = message
                handled += 1
            }
            // Add stdin, the application's listener, and client sockets to this poll batch.
            // Handle their readiness on every iteration, including when the bus budget is full.
            let fds = std.os.poll_batch_fd(bus.borrow_fd(), std.os.POLLIN)
            let _: i32 = try {
                std.os.Libc.poll(mut fds, std.ffi.CNfds.from_u64(1), if handled == 64 { 0 } else { -1 })?
            } catch {
                std.os.Errno { code } => if code == std.os.EINTR { 0 } else { fail std.os.Errno { code } },
            }
        }
    }
}
```

Only monitor the borrowed descriptor. Do not read, write, close, or change its
flags externally. The connection owns framing and keeps its socket nonblocking.
Sending remains synchronous with bounded backpressure: `send(message, timeout_ms)`
defaults to five seconds, and `call` uses one deadline for sending and receiving
the reply. Zero sending budget fails immediately. A send failure can leave a
partial frame, so subsequent I/O fails `Error.Closed`; close and reconnect.
Authentication writes also have five-second deadlines. Connection setup remains
synchronous. There is no asynchronous output queue.

## Resource limits

`Conn.open(path, limits)`, `Conn.system(limits)`, and `Conn.session(limits)` accept
an optional `Limits`. Existing calls without that argument retain their syntax.
The defaults are:

| Limit | Default |
| --- | ---: |
| `max_message_bytes` | 128 MiB (D-Bus protocol maximum) |
| `max_queued_messages` | 1024 |
| `max_queued_bytes` | 8 MiB |

`max_message_bytes` restricts individual incoming frames. Once its 16-byte fixed
header is available, a frame exceeding that limit fails
`Error.Wire(WireError.TooLarge)`, without waiting for or decoding its body. The
protocol maximum still applies if the configured limit is larger.

The queue limits bound messages received while `call` waits for its own reply.
Both must permit a message; setting either queue limit to zero disallows queuing.
Overflow fails `Error.QueueFull`, with no silent dropping or coalescing. Close and
reconnect after overflow or a wire error; the overflowing message is not retained.
Draining the queue releases its byte allowance. FIFO removal uses `VecDeque`.

Byte limits count encoded wire bytes, not total decoded heap usage. Decoded values
have additional overhead. The connection also retains a reusable 64 KiB read
buffer and can read ahead by a chunk beyond an incomplete frame.

## UDisks and authorization

The existing value codec supports UDisks' `a{oa{sa{sv}}}` managed objects,
`a{sv}` method options, and `ay`/`aay` device and mount paths. Service-specific
interpretation and removable-media policy belong in the application.

For explicit user actions that may prompt, construct a `Message.call`, set
`message.flags = dbus.ALLOW_INTERACTIVE_AUTHORIZATION`, and use `Conn.call`.
Automatic operations should leave that flag unset and set UDisks'
`auth.no_user_interaction` option to `true`. Existing message flags can be combined
with bitwise `|`.

Install signal matches before requesting the initial snapshot. After a connection
failure, create a new `Conn`, reinstall matches, and fetch a fresh snapshot.
`NameOwnerChanged` reports service restarts on a still-connected bus. Reconnection,
owner-change handling, refresh coalescing, and device identity validation remain
application responsibilities.

## Verification

```sh
blood test pkg/dbus/conn_poll_tests.blood pkg/dbus/wire_tests.blood
sh tests/dbus-private.sh
blood check
blood lint
blood build btctl.main -o /tmp/btctl
```

The socket-pair tests cover partial and coalesced frames, polling with other
inputs, zero-wait reads, large frames, asynchronous replies, queued signals,
resource limits, timeouts, closure, and authorization flag encoding.
The private-bus runner requires `dbus-run-session`; it verifies authentication,
serial matching, subscription/removal, signal ordering during synchronous calls,
and filtered `NameOwnerChanged` delivery. It never uses the host buses or devices.
Bare `blood test` explicitly skips these integration tests unless
`DBUS_TEST_BUS_ADDRESS` is supplied. The pre-existing live tests retain their
original behavior.
