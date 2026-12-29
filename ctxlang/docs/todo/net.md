# Networking and TLS: design

Status: **design**, threads.md's item 1, **built** (Order of work, 1 to 11): addresses, `Net`, `net::Error` and TCP are std/net.ctx and the layers', with
`task::wait_all_for` and libraries linked by use; so are the host's interfaces and connecting from
one (Interfaces; Connecting from a source); TLS is std/tls/ and the layers' `os::Tls` (TLS,
Built). TCP's and TLS's tests (Testing, Built for TCP, Built for TLS) run on Windows and on Linux;
macOS's layer is compiled from them as far as C's syntax and types, never run on a Mac. It is written against the tasks'
contract as built (internals.md, Tasks): the Threaded backend, `task::Cancel` and its four functions, cancellation that
fails blocking calls, and the layers' cancellable waits that `proc` already uses. http.md is built on
top of it. TLS is OpenSSL 3 on every platform, verified by the operating system on Windows and
macOS (TLS, OpenSSL).

## Why

A program that serves or fetches anything over a network needs sockets, names, and TLS. ctxlang has
files, pipes and child processes, each behind a capability, each with blocking calls that a task can
cancel. Networking is the case tasks were shaped around: many connections open at once, each a
task, each blocked in a receive most of its life, and a server that stops by cancelling the task that
accepts. What tasks fixed for it (internals.md, Tasks: Capabilities; How std's IO takes part): blocking calls,
`..task::Cancel` in `Net`, `task::cancelled` among its errors, and a row in Cancellation's table.

## What other languages learned

- **Go** has one `net` package over a poller of its own (epoll, kqueue, IOCP), so every call blocks
  the goroutine, not the thread, and deadlines are a socket's state (`SetDeadline`) rather than a
  cancellation of the caller. Name lookup is pure Go (reading resolv.conf and hosts, speaking DNS
  itself) unless the system's resolver is needed, which then runs on a blocked thread. Its TLS is
  written in Go; on Windows and macOS it verifies chains with the OS (`CertGetCertificateChain`,
  `SecTrustEvaluateWithError`) and on Linux reads the distribution's bundle.
- **Rust's std** has blocking `TcpStream`, `TcpListener` and `UdpSocket`, with read and write timeouts
  as socket options, and no TLS. Libraries split three ways: `native-tls` binds each OS's TLS (Schannel,
  Secure Transport, OpenSSL), `openssl` binds one library, and `rustls` is TLS in Rust, with
  `rustls-platform-verifier` handing chain verification to the OS.
- **Zig** has TLS 1.2 and 1.3 client code in std (`std.crypto.tls`), with its own crypto, and builds a
  certificate bundle by reading the OS's store (files on Linux and macOS, the ROOT store's
  certificates on Windows). Reading the Windows store has a known gap: Windows installs roots on
  demand, while building a chain (below), so a store read up front can lack the root a server needs.
- **Python** wraps OpenSSL. On Windows `load_default_certs` enumerates the system store, with the same
  gap; the `truststore` package exists to verify through the OS instead.
- **What the operating systems allow**: every socket call can be waited on (poll, kqueue, overlapped
  IO), so every blocking call but name lookup can be cancelled; Windows' `GetAddrInfoExW` can be too
  (Name lookup). TLS libraries that work over memory buffers (OpenSSL's BIOs, Schannel's SSPI,
  rustls) leave the socket to the caller, so TLS needs no cancellation of its own.

ctxlang's shape follows from what it already has: blocking calls everywhere (internals.md, Tasks,
Decisions, 3), a capability that says who may touch the network, a declared open error set as `proc` has,
the layers' waits for cancellation, and TLS as a state machine over buffers so that net is the only
code that blocks.

## Shape

```
fn echo { mut net: Net, socket: net::Socket } -> ! {
    defer net::close{ &net, socket }
    let mut buf: [4096]u8
    while true {
        let n = try net::receive{ &net, socket, into = buf[..] }   // a reset fails this handler alone
        if n == 0 { return }                                    // the peer finished sending
        _ = try net::send{ &net, socket, bytes = buf[..n] }
    }
}

fn main { mut io: Io, mut net: Net, mut threads: Threads } -> i32 {
    let mut err = io::to_stderr{ &io }
    let listener = net::listen{ &net, address = "127.0.0.1:7000", backlog = 0 } iferr { return 1 }
    defer net::close_listener{ &net, listener }
    // A handler's failure cancels no other handler: the group keeps it for wait_failure.
    let mut handlers = task::Group{ failures = task::Failures::keep, .. }
    while true {
        let socket = net::accept{ &net, listener } iferr { break }
        // What failed since the last accept, without waiting for more.
        while true {
            let failure = task::run_within{ cancel = &threads, nanoseconds = 0, run = task::wait_failure{ &threads, group = &handlers, _ } } iferr { break } ifnull { break }
            _ = @fmt(&err, "a connection failed: {}\n", failure)
        }
        task::start_concurrent_in{ &threads, group = &handlers, run = echo{ &net, socket, _ } } iferr {
            net::close{ &net, socket }
        }
    }
    return 0
}
```

- **`Net` is a capability** that `main` receives, as `Fs` and `Proc` are. Every function of `net` and
  `tls` takes it.
- **Sockets are handles**, `net::Socket{ id }`, as `proc::Pipe` is: a descriptor or a Windows
  `SOCKET`. Copying one copies the number; closing is the program's, once.
- **Calls block.** `accept`, `connect`, `receive`, `send` and name lookup block the calling task's
  worker on the Threaded backend and its fiber on Evented, and fail with `task::cancelled` when the
  task is asked to stop. There are no timeout parameters: a deadline is `task::run_within`'s,
  past which they fail with `task::deadline_passed` (Timeouts).
- **TLS is a stream over a socket**, `tls::Stream`, whose engine works on buffers; `net` does its IO,
  so TLS blocks and cancels as sockets do.

## The capability

```
capability Net { ..task::Cancel, ..os::Net, ..os::Interfaces, ..os::Tls }
```

- `task::Cancel`, so that every blocking call checks and waits on the task's cancel object
  (internals.md, Tasks, Capabilities).
- `os::Net`, the platform layer's permission and state for sockets (below), as `Proc` includes
  `os::Proc`. On Windows it holds Winsock's statics; on Linux and macOS it is empty, since sockets are
  the C library's.
- `os::Interfaces`, the layer's permission to list interfaces, apart from `os::Net` so that a program
  links Windows' `iphlpapi` only if it lists them. Empty on Linux and macOS.
- `os::Tls`, the layer's capability for OpenSSL, which every extern fn of the binding takes, and which
  names the libraries OpenSSL is linked from on that platform (TLS, OpenSSL). The interpreter's is
  empty.

As built. On Linux and macOS, which share std/os/posix, `os::Tls` is `{ ..sys::Tls }`, and each
one's `sys::Tls` names its libraries.

Each has only statics or nothing, so `Net` is a capability without fields, which `main` may receive
(spec §15, rule 1; Entry point, rule 2). TLS takes `Net` and has no capability of its own: it does
nothing beyond `Net`'s sockets but read the trust store, which is part of reaching the network.

**How it reaches the layer.** The public functions in std/net.ctx call `os::` functions that every
layer declares identically, each declaring `net::Error` (spec §8, Errors, rule 14), as `proc` calls
`os::pipe_read`. They take `mut net: Net`, the layer's own `os::Net`, and those that block also
`mut cancel: task::Cancel`, called as `os::tcp_receive{ &net, cancel = &net, ... }`: std's `Net`
converts to both (internals.md, Tasks, Decisions made building it, 2). As built, TCP's are:

```
namespace os {
    fn tcp_connect { mut net: Net, mut cancel: task::Cancel, address: net::Address, source: net::Source } -> net::Error!u64
    fn tcp_listen { mut net: Net, address: net::Address, backlog: u32 } -> net::Error!u64
    fn tcp_accept { mut net: Net, mut cancel: task::Cancel, listener: u64, family: u8 } -> net::Error!u64
    fn tcp_receive { mut net: Net, mut cancel: task::Cancel, socket: u64, into: []mut u8 } -> net::Error!usize
    fn tcp_send { mut net: Net, mut cancel: task::Cancel, socket: u64, bytes: []u8 } -> net::Error!usize
    fn tcp_shutdown { mut net: Net, socket: u64, how: net::Shutdown } -> net::Error!
    fn tcp_close { mut net: Net, socket: u64 }                         // a socket or a listener
    fn tcp_get_address { mut net: Net, socket: u64, peer: bool } -> net::Error!net::Address
    fn tcp_set_no_delay { mut net: Net, socket: u64, on: bool } -> net::Error!
    fn tcp_set_keep_alive { mut net: Net, socket: u64, idle_seconds: u32 } -> net::Error!

    fn udp_bind { mut net: Net, address: net::Address, interface: u32 } -> net::Error!u64
    fn udp_send { mut net: Net, mut cancel: task::Cancel, socket: u64, to: net::Address, bytes: []u8 } -> net::Error!
    fn udp_receive { mut net: Net, mut cancel: task::Cancel, socket: u64, into: []mut u8 } -> net::Error!net::Received
    fn udp_set_broadcast { mut net: Net, socket: u64, on: bool } -> net::Error!
    fn udp_set_receive_buffer { mut net: Net, socket: u64, bytes: u32 } -> net::Error!u32
    fn net_lookup { mut net: Net, mut cancel: task::Cancel, host: []u8, port: u16, into: []mut net::Address } -> net::Error!usize
}
```

`receive` of 0 bytes and `send`'s loop are std/net.ctx's, as are TCP_NODELAY on what `connect` and
`accept` make (the socket closed if it can't be set) and a listener's family. A datagram socket is closed
and gives its address by `tcp_close` and `tcp_get_address`.

**Winsock's start.** Windows needs `WSAStartup` before the first socket call, and a lookup of
`ConnectEx` and `AcceptEx` (`WSAIoctl` with `SIO_GET_EXTENSION_FUNCTION_POINTER`, so `mswsock` isn't
linked). The layer does both the first time a socket is made, behind a once-guard as `task::table`
makes the table (`ready`: 0, then 1 while it runs, then 2), and keeps the pointers in statics:

```
namespace os {
    #c_link{ lib = "ws2_32" }
    capability Net {
        static ready: u32,              // WSAStartup and the lookups done: 0, 1 while they run, 2
        static connect_ex: ?*u8,        // ConnectEx, called through @cast(ConnectExFn, p)
        static accept_ex: ?*u8,         // AcceptEx
    }
}
```

`WSACleanup` is never called: the process's end releases Winsock, as it releases every handle.

### What a program without networking pays

Nothing. A program that doesn't take `Net` reaches none of its functions, so ctxc lowers none of them
(lowering starts from `main` and takes what it reaches), and links no library for them: `ws2_32` on
Windows, and the TLS engine's libraries everywhere, are linked only when a reached extern fn takes a
capability that names them (Language and driver change, below). A program that takes `Net` but never
uses TLS links no TLS library, for the same reason. No start-up work runs before the first socket.

## Language and driver change: libraries linked by use

Today std's extern fns are the C library's and kernel32's, which every program links (spec §18,
Extern functions, rule 7), and a program's own libraries are its build program's `build::link`. Neither
fits: a single-file program that opens a socket on Windows must link `ws2_32`, and one that doesn't
mustn't.

1. `#c_link{ lib = "...", archive = false, framework = false, dirs = [] }`, a compiler attribute whose
   fields are literals, on a capability declaration names a C library its extern fns need. Several may
   be given. `lib` may be
   `:FILE`, which GNU ld takes as that file's name (`-l:libssl.so.3`); `framework` makes it a macOS
   framework (`-framework LIB`).
2. A program links each library named by a capability that some extern fn it calls takes, directly
   or through one it includes; ctxc collects them while lowering, as it decides a program is threaded,
   and passes `-lLIB` after the objects, in the order they were first reached.
3. `archive = true` links the static archive `libLIB.a`, found in `CTX_LIB_PATH`'s directories
   (separated as PATH is), then where the C compiler finds it (`-print-file-name`), then in `dirs`, and
   passes its path. It fails, naming the archive and the places it looked, if there is none. This is
   for libraries an executable shouldn't need beside it at run time (TLS, OpenSSL).
4. A library's own dependencies are its declaration's: Windows' `os::Tls` names `crypt32`, `ws2_32`
   and `bcrypt` after `ssl` and `crypto`.
5. `ctxc build OUT.c STD... -- FILE...` links for the platform of the layer it is given (the OS
   whose folder of std/os holds one of its files, by its absolute, normalized path, however it is
   written), not the one it runs on: a framework is linked
   for macOS's layer from any machine, and an archive for another platform isn't looked for where
   this machine's C compiler looks. Found building TLS: before, the host decided, so the macOS
   layer's TLS couldn't be built anywhere but on a Mac (tests/cases/CLink/build_for_another_layer).

Spec §18 gains the attribute; §17's table says which of std's capabilities name which libraries.

## Addresses

```
namespace net {
    // An IP address. A v6 address's `scope` is the interface a link-local address is on (its
    // index; `%N` in text), 0 otherwise.
    union Ip {
        v4{ octets: [4]u8 },
        v6{ octets: [16]u8, scope: u32 },
    }

    // An IP address and a port.
    struct Address { ip: Ip, port: u16 }

    const LOOPBACK_V4: Ip = Ip::v4{ octets = [127, 0, 0, 1] }
    const LOOPBACK_V6: Ip = Ip::v6{ octets = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1], scope = 0 }
    const ANY_V4: Ip = Ip::v4{ octets = [0, 0, 0, 0] }
    const ANY_V6: Ip = Ip::v6{ octets = [0; 16], scope = 0 }

    error bad_address{ at: usize }      // text that isn't an address: the offset of what's wrong

    // "127.0.0.1", "::1", "fe80::1%3": an address's text, as RFC 4291 and inet_pton read it.
    fn parse_ip { text: []u8 } -> !Ip

    // "127.0.0.1:80", "[::1]:443": an address and a port. The port is required.
    fn parse_address { text: []u8 } -> !Address

    // parse_address as a `#comptime` fn: `net::from_literal{ "127.0.0.1:8080" }` is parsed
    // while compiling (spec §18, Comptime fns).
    #comptime
    fn from_literal { s: strlit } -> !Address

    // @fmt writers (spec §13): "127.0.0.1", "::1" in RFC 5952's shortest form, "[::1]:443".
    #write
    fn push_ip(S) { mut b: utf8::Builder(S), ip: Ip } -> !
    #write
    fn push_address(S) { mut b: utf8::Builder(S), address: Address } -> !

    fn is_loopback { ip: Ip } -> bool
    fn eq_ip { a: Ip, b: Ip } -> bool
}
```

These are pure: no capability, so they run in the interpreter and while compiling. An IPv4-mapped
IPv6 address (`::ffff:1.2.3.4`) stays a v6 address: no socket of net's ever produces one, since
listeners are IPv6-only (Listening).

Built (Order of work, 3), with what the text reads settled as inet_pton reads it, and std/net.ctx's
header saying it in full:

- **v4** is four decimal numbers to 255, none with a leading zero (`01` would be octal to some
  readers and decimal to others), so `1.2.3` and `1.2.3.4.5` aren't addresses.
- **v6** may end in a dotted IPv4 address as its last two groups, as inet_pton and RFC 4291 read
  it. Written, only an IPv4-mapped address (`::ffff:0:0/96`) keeps the dotted tail, as RFC 5952 §5
  writes it; any other, the deprecated `::1.2.3.4` included, is written in hexadecimal.
- **A scope** is a decimal `u32`. An interface's name (`%eth0`) is bad text at its first letter: its
  index is the system's to give, and parsing takes no capability. `%0` is no scope.
- **A port** is a decimal `u16` without a leading zero.
- **`at`** is the first byte that can't continue an address, or where a number starts whose value
  or leading zero is wrong, or the text's length when it ends too soon; in `parse_address` it counts
  from the text's start, brackets included.
- **`is_loopback`** of an IPv4-mapped `::ffff:127.0.0.1` is false: it is a v6 address that isn't `::1`.

## Name lookup

```
// The addresses of `host` (a name, or an address's text, which is parsed without a lookup), with
// `port`, into `into`: how many, at most into.len, in the order the system prefers (RFC 6724).
// Fails with not_found when the name has none, and lookup_failed when the resolver couldn't say.
fn lookup { mut net: Net, host: []u8, port: u16, into: []mut Address } -> !usize
```

The system's resolver, so `hosts` files, search domains, mDNS and whatever the system is configured
for all apply: `getaddrinfo` on Linux and macOS, `GetAddrInfoExW` on Windows, with `AF_UNSPEC`, a
stream socket, and `AI_ADDRCONFIG` (no IPv6 results on a host without IPv6). What the resolver
allocates is freed before `lookup` returns; nothing of the caller's is allocated.

**Cancellation.**

- **Windows: interruptible.** `GetAddrInfoExW` with an `OVERLAPPED` whose `hEvent` is a manual-reset
  event, and a `lpHandle` for cancelling, completes asynchronously (Windows 8 and later). The layer
  waits with `WaitForMultipleObjects` on that event and the task's cancel event. Asked to stop, it
  calls `GetAddrInfoExCancel` with the handle, which doesn't block, then waits for the event, which
  the cancelled query still sets; `GetAddrInfoExOverlappedResult` then gives `WSA_E_CANCELLED`, and
  `lookup` fails with `task::cancelled`. A query that completed first stands, and its result is
  returned, as internals.md says of any operation (Tasks, Cancellation; verified against Microsoft's documentation of
  `GetAddrInfoExW` and its sample, which cancels the same way).
- **Linux and macOS: checked before only**, as the cancellation table already says (internals.md, Tasks). `getaddrinfo` can't be
  interrupted; `getaddrinfo_a` is glibc's alone, and runs the query on a thread of its own anyway. A
  cancel then waits for the lookup to end: at most the resolver's timeout times its attempts times its
  servers (`timeout:5 attempts:2` by default in resolv.conf, so 10 s for one server).

Considered and rejected for POSIX: a resolver written in ctxlang, as Go has, which could be cancelled
(DNS over UDP is waited on with poll), but which would ignore what the system is configured with
beyond resolv.conf and hosts (nsswitch on Linux, per-domain resolvers and mDNS on macOS), so a name
that every other program resolves wouldn't resolve in a ctxlang one; and on macOS `DNSServiceGetAddrInfo`
(dns_sd), whose descriptor can be polled with the cancel pipe, but which is a second resolver path
with its own behaviour, for one platform. A lookup ends in resolver time, as a file call ends in disk
time.

**Names outside ASCII** are passed as given: `lookup` doesn't apply IDNA (UTS #46's mapping and
Punycode), which needs Unicode tables std doesn't have. A program gives an internationalized name in
its ASCII form (`xn--...`). Windows applies IDNA itself to non-ASCII names; Linux's and macOS's
resolvers mostly don't, so the ASCII form is the portable one.

Built as declared, with what building it settled:

- **What is no name** fails with `not_found` in std, before any system sees it: an empty one, for which
  Windows gives the host's own addresses, one with a NUL, which would end it early, and one past 254
  bytes.
- **A cancelled query's event is waited for** on Windows, whatever the cancel says, since the system may
  write to the result until it is set.
- **The question isn't kept to an interface.** It is the system's resolver that asks, so a program that
  keeps its sockets to one (Connecting from a source) still looks names up as the system is set to. One
  that mustn't asks a server it chose itself, over a socket of `bind_datagram_through`.

## TCP

```
namespace net {
    // A connected TCP socket: a file descriptor, or a Windows SOCKET.
    struct Socket { id: u64 }

    // A listening TCP socket. `family` is 4 or 6: what Windows' AcceptEx makes its socket of.
    struct Listener { id: u64, family: u8 }

    enum Shutdown: u8 { send, receive, both }

    // Connects to `address`. TCP_NODELAY is set on the socket (Options).
    fn connect { mut net: Net, address: Address } -> !Socket

    // Looks `host` up and connects to its addresses in turn: the first that connects, or the
    // last one's error. At most 16 are tried.
    fn connect_host { mut net: Net, host: []u8, port: u16 } -> !Socket

    // A socket listening on `address`; port 0 takes one the system picks (listener_address says
    // which). `backlog` is the queue of connections not yet accepted; 0 for the system's most.
    fn listen { mut net: Net, address: Address, backlog: u32 } -> !Listener

    // Waits for a connection and returns it, with TCP_NODELAY set.
    fn accept { mut net: Net, listener: Listener } -> !Socket

    // Receives at most into.len bytes. Returns how many; 0 once the peer has finished sending
    // (it shut down its sending side, or closed). It waits until there is something.
    fn receive { mut net: Net, socket: Socket, into: []mut u8 } -> !usize

    // Sends all of `bytes`, waiting while the system's buffer is full. Returns bytes.len.
    fn send { mut net: Net, socket: Socket, bytes: []u8 } -> !usize

    // Ends one direction or both: `send` tells the peer this end has finished (its receive
    // returns 0), and the socket may still receive.
    fn shutdown { mut net: Net, socket: Socket, how: Shutdown } -> !

    // Closes the socket. Data already sent still goes. No task may be using it.
    fn close { mut net: Net, socket: Socket }
    fn close_listener { mut net: Net, listener: Listener }

    fn local_address { mut net: Net, socket: Socket } -> !Address
    fn listener_address { mut net: Net, listener: Listener } -> !Address
    fn peer_address { mut net: Net, socket: Socket } -> !Address
}
```

Built (Order of work, 4 to 6) as declared, with what building it settled:

- **The layers' sockets.** On Linux `socket` and `accept4` take `SOCK_NONBLOCK | SOCK_CLOEXEC`; on
  macOS, whose calls take no flags, `fcntl` sets `FD_CLOEXEC` and `O_NONBLOCK` and `setsockopt`
  `SO_NOSIGPIPE` right after `socket` or `accept`, and a socket that can't have them is closed.
  `connect` that `EINTR` interrupts is waited for as one in progress, since it goes on without the
  call.
- **Linux's `accept`** passes on a pending connection's network errors (`ENETDOWN`, `EPROTO`,
  `ENOPROTOOPT`, `EHOSTDOWN`, `ENONET`, `EHOSTUNREACH`, `EOPNOTSUPP`, `ENETUNREACH`), which
  accept(2) says to treat as `EAGAIN`: the layer accepts again, so `accept` fails only for the
  listener's own errors.
- **The backlog** for 0 is the largest `int`, which Linux and macOS cut to their limits
  (`net.core.somaxconn`, `kern.ipc.somaxconn`), and Windows' `SOMAXCONN` is: the system's most,
  where C's `SOMAXCONN` is a header's guess (4096 or 128).
- **Keep-alive** past what the system takes fails with `other`: Linux's `TCP_KEEPIDLE` is at most
  32767 seconds.

**Partial IO**, as `proc`'s: `receive` returns what is there, at least one byte unless the peer is
done; `send` loops until every byte is sent, each round the layer's `tcp_send` of some of them. A
receive of 0 bytes asked for returns 0 without a call.

**Sharing.** A socket may be used by two tasks at once, one receiving and one sending: the systems
allow it, and the layer's operations each have their own `OVERLAPPED` or `poll`. Two receiving at
once is allowed and splits the stream between them in an unspecified way. `close` while another task
uses the socket is the program's error, as closing a file another thread reads: on POSIX the number
may already name another descriptor. The program cancels and waits for the tasks first.

**Signals.** A send to a peer that has gone raises SIGPIPE on Linux and macOS unless asked not to:
the Linux layer sends with `MSG_NOSIGNAL`, and the macOS layer sets `SO_NOSIGPIPE` on each socket it
makes or accepts. `send` then fails with `closed`. A setting on `main` for broken pipes, which isn't
built, would be about pipes and standard output; sockets never raise the signal, whatever it says.

**Inheritance.** Sockets aren't inherited by children `proc` starts: `SOCK_CLOEXEC` and `accept4` on
Linux, which forks; on macOS `posix_spawn`'s `POSIX_SPAWN_CLOEXEC_DEFAULT` already keeps them, and
`FD_CLOEXEC` is set as well; on Windows `WSA_FLAG_NO_HANDLE_INHERIT`, beside `proc`'s handle list.

**`connect_host`** tries addresses one after another, and stops at the first that was cancelled or ran
past its deadline.

**Happy Eyeballs is out of scope** (RFC 8305: start a connect to the first address, start the next
250 ms later if none has connected, take the first that does). It needs concurrent connects, so
`Threads`, which `net`'s functions don't take: `Net` is permission to reach the network, not to run
tasks (internals.md, Tasks, Decisions, 2). A program composes it from `lookup` and `connect` in tasks:

```
struct Race { lock: mutex::Mutex, socket: ?net::Socket, last: ! }
error connected                 // the winner's: a group's first error cancels the rest

fn attempt { mut net: Net, mut threads: Threads, address: net::Address, delay_ns: u64, race: *mut Race } -> ! {
    thread::sleep{ &threads, nanoseconds = delay_ns }       // returns early when cancelled
    let socket = net::connect{ &net, address } iferr err{ error } {
        mutex::lock{ mutex = &race.lock }
        race.last = error
        mutex::unlock{ mutex = &race.lock }
        return                                              // a loser's failure cancels nothing
    }
    mutex::lock{ mutex = &race.lock }
    defer mutex::unlock{ mutex = &race.lock }
    if race.socket != null {
        net::close{ &net, socket }                          // another won meanwhile
        return
    }
    race.socket = socket
    return connected
}

fn connect_racing { mut net: Net, mut threads: Threads, addresses: []net::Address } -> !net::Socket {
    let mut race = Race{ lock = mutex::make{}, socket = null, last = net::unreachable }
    defer mutex::free{ mutex = &race.lock }
    let mut tries: task::Group
    let mut i: usize = 0
    while i < addresses.len and i < 8 {
        try task::start_concurrent_in{ &threads, group = &tries, run = attempt{ &net, &threads, address = addresses[i], delay_ns = @as(u64, i) * 250000000, race = &race, _ } }
        i = i + 1
    }
    _ = task::wait_all{ &threads, group = &tries } iferr {}  // `connected`, or every attempt ended
    if let s = race.socket { return s }
    match race.last {
        ok => { return net::unreachable }
        err{ error } => { return error }                    // the last attempt's failure
    }
}
```

### Listening

`listen` sets, without options:

- `SO_REUSEADDR` on Linux and macOS, so a server restarts while its old connections are in
  TIME_WAIT. On Windows `SO_EXCLUSIVEADDRUSE` instead: Windows' `SO_REUSEADDR` lets another program
  bind the same port and take its connections.
- `IPV6_V6ONLY` on an IPv6 listener, everywhere. A listener on `[::]` takes IPv6 connections only,
  and peers' addresses are never v4-mapped; a server for both listens twice, a task each. The
  systems' defaults differ (Linux dual-stack, Windows IPv6-only, OpenBSD with no choice), so one
  setting gives one behaviour.
- The backlog, the system's most for 0 (TCP, Built).

### A server

A task per connection, in a group, so stopping the server (cancelling the task that runs `serve`)
stops every handler, and `serve` returning, by any path, waits for them: the group is its local.
The group keeps its tasks' failures (`task::Failures::keep`, spec §17, `task`), so a handler whose
peer resets its connection fails alone, and its error waits in the group until `serve`, its
holder and so the only task that may read it, takes it with `task::wait_failure`: between
accepts, with a deadline of 0, and once a second when no client connects, its accept's deadline.
This one counts them; a program's would log them.
`mem` gives pages and never takes them back, so a connection's memory is reused: a handler that ends
puts its `Connection` on the server's free list, under a mutex. A handler is
given `c` with `sync::own` (spec §17, `sync`): it is the handler's alone until it gives it back, and the
server it points to is behind its mutex or atomic. It compiles
against the built API, with a `serve_requests` of the program's; tests/cases/Net/tcp_group_server
runs it (Testing 4).

```
struct Connection { socket: net::Socket, server: *mut Server, next: ?*mut Connection }
struct Server {
    lock: mutex::Mutex,
    free: ?*mut Connection,         // connections to reuse
    failed: u64,                    // handlers that failed, atomically
}

fn give_back { server: *mut Server, c: *mut Connection } {
    mutex::lock{ mutex = &server.lock }
    c.next = server.free
    server.free = c
    mutex::unlock{ mutex = &server.lock }
}

fn take_connection { mut mem: Mem, server: *mut Server } -> ?*mut Connection {
    mutex::lock{ mutex = &server.lock }
    defer mutex::unlock{ mutex = &server.lock }
    if let c = server.free {
        server.free = c.next
        return c
    }
    let page = mem::pages{ &mem, size = @size_of(Connection) } ifnull { return null }
    return @cast(*mut Connection, &page[0])
}

fn handle { mut net: Net, connection: sync::Owned(*mut Connection) } -> ! {
    let c = sync::take{ owned = connection }
    defer give_back{ server = c.server, c }
    defer net::close{ &net, socket = c.socket }
    return serve_requests{ &net, socket = c.socket }    // requests and responses until the peer closes
}

// Counts the failures `handlers` holds, without waiting for more.
fn count_failures { mut threads: Threads, server: *mut Server, mut handlers: task::Group } {
    while true {
        _ = task::run_within{ cancel = &threads, nanoseconds = 0, run = task::wait_failure{ &threads, group = &handlers, _ } } iferr { return } ifnull { return }
        _ = @atomic_add(&server.failed, 1)
    }
}

fn serve { mut net: Net, mut mem: Mem, mut threads: Threads, server: *mut Server, listener: net::Listener } -> ! {
    let mut handlers = task::Group{ failures = task::Failures::keep, .. }
    while true {
        count_failures{ &threads, server, &handlers }
        let socket = task::run_within{ cancel = &threads, nanoseconds = 1000000000, run = net::accept{ &net, listener, _ } } iferr err{ error } {
            if error is task::deadline_passed { continue }  // no client for a second: count again
            return error                                    // cancelled when serve's task is
        }
        let c = take_connection{ &mem, server } ifnull {
            net::close{ &net, socket }
            continue
        }
        c.* = Connection{ socket, server, next = null }
        task::start_concurrent_in{ &threads, group = &handlers, run = handle{ &net, connection = sync::own{ value = c }, _ } } iferr err{ error } {
            net::close{ &net, socket }
            give_back{ server, c }
            return error
        }
    }
}
```

### Options

```
// Nagle's algorithm off (true, the default net sets) or on.
fn set_no_delay { mut net: Net, socket: Socket, on: bool } -> !

// TCP keep-alive: probes after `idle_seconds` without traffic, at the system's interval and
// count; 0 turns it off. A peer that never answers then fails receive with timed_out.
fn set_keep_alive { mut net: Net, socket: Socket, idle_seconds: u32 } -> !
```

- **TCP_NODELAY is on** for every socket `connect` and `accept` make, as Go does. With Nagle's
  algorithm on, a message written as a head and then a body waits for the peer's delayed
  acknowledgement, 40 to 200 ms; a program that writes many small pieces should buffer them, which
  `http` and `tls` do.
- **Keep-alive** is `SO_KEEPALIVE` with `TCP_KEEPIDLE` (Linux; Windows 10 1709 and later),
  `TCP_KEEPALIVE` (macOS).
- **Not offered**, each with its reason: buffer sizes (`SO_SNDBUF`, `SO_RCVBUF`; the systems tune
  them per connection, and a fixed size turns that off), `SO_LINGER` (a close that resets or blocks;
  `shutdown` and `close` cover orderly ends, and a reset is what closing a socket with unread data
  does already), receive and send timeouts (`SO_RCVTIMEO`; deadlines are cancellation, Timeouts).

### Connecting from a source

```
// Where a connection leaves this host from.
union Source { any, address{ ip: Ip }, interface{ index: u32 } }

// As connect, from `source`. One that can't be had fails the call.
fn connect_from { mut net: Net, address: Address, source: Source } -> !Socket
```

For a program that must keep to one network, as one that may use only a VPN. `connect` is
`connect_from` with `any`.

- **`interface` is a promise, `address` is a label.** On Linux and macOS the route is chosen by where a
  connection goes, not by the address it is bound to, so `address` alone can leave through any
  interface. `interface` sets `SO_BINDTOIFINDEX` (Linux),
  `IP_BOUND_IF` or `IPV6_BOUND_IF` (macOS), `IP_UNICAST_IF` or `IPV6_UNICAST_IF` (Windows, whose v4 one
  takes the index in network order), and the system then reaches nothing through another.
- **It never falls back.** Index 0, which each system takes as no interface in particular, and one that
  no interface has fail with `address_unavailable`. An address of the other version than the one
  connected to fails with `unsupported_address`, which the systems each report differently.
- **An index, not a name**: it is what macOS and Windows take, and what a v6 scope is. An interface made
  anew, as some VPNs' are on each connection, has a new one, so a program keeps the name and looks the
  index up in `list_interfaces`.
- **A v6 scope doesn't lead elsewhere.** The systems take an address's scope over the socket's
  interface: Linux binds the socket to the scope's, and sends a datagram through it. So an address whose
  scope is another interface is refused before any system sees it: `unreachable` as a destination,
  `address_unavailable` for `bind_datagram_through`.
- **What the options don't check**, the layers do: Linux takes an index no interface has, so the layer
  asks for its name first; Windows reads a v4 index of more than 24 bits as an address.
- Linux before 5.7 wants `CAP_NET_RAW` for it: the call fails with `permission_denied`. Before 5.0 there
  is only `SO_BINDTODEVICE`, by a name that another interface could have taken meanwhile, so the call
  fails there (`other`).

## Interfaces

```
struct Interface {
    name: []u8, description: []u8, index: u32,
    up: bool, loopback: bool, point_to_point: bool, physical: ?bool,
    addresses: []Ip,
}

fn list_interfaces(S) { mut net: Net, mut heap: S, realloc: alloc::Fn(S) } -> ![]mut Interface
fn free_interfaces(S) { mut heap: S, realloc: alloc::Fn(S), interfaces: []mut Interface }
```

What the system says of each interface, and no judgement of it: which is a VPN is a guess, and a
program's own.

- **The layer** gives a snapshot that is walked twice, to count and then to copy into one allocation, as
  `fs::list_entries` makes: `os::interfaces_open`, `interfaces_next`, `interfaces_address`,
  `interfaces_rewind` and `interfaces_close`.
- **Windows**: `GetAdaptersAddresses`, with `GetIfEntry2` for `physical`. An address that isn't
  preferred yet, or any more, is left out. `name` is the friendly one, which the system's settings show.
- **Linux and macOS**: `getifaddrs`, whose entries, one for each address and one for the link, are put
  together by name. They don't say what is hardware, so `physical` is null.

Notice of a change isn't offered: each system has a mechanism of its own (`NotifyIpInterfaceChange`,
netlink, a routing socket), and a program that follows an interface can list again.

## UDP

In: datagrams can't be built from TCP, and programs need them (game networking, discovery, DNS, time).
It is four calls over the machinery TCP needs anyway.

```
namespace net {
    struct Datagram { id: u64, family: u8, interface: u32 }

    // What receive_from got: its length, its sender, and whether it was longer than `into`
    // (the rest is lost, as UDP does).
    struct Received { len: usize, from: Address, truncated: bool }

    // A UDP socket bound to `address`; port 0 for one the system picks.
    fn bind_datagram { mut net: Net, address: Address } -> !Datagram

    // As bind_datagram, sending through interface `index` and no other.
    fn bind_datagram_through { mut net: Net, address: Address, index: u32 } -> !Datagram

    // Sends one datagram. Fails with message_too_large past what the path allows.
    fn send_to { mut net: Net, datagram: Datagram, to: Address, bytes: []u8 } -> !

    // Waits for one datagram.
    fn receive_from { mut net: Net, datagram: Datagram, into: []mut u8 } -> !Received

    // Allows sending to a broadcast address.
    fn set_broadcast { mut net: Net, datagram: Datagram, on: bool } -> !

    // Asks for room for datagrams that wait to be received, and gives the room there is.
    fn set_receive_buffer { mut net: Net, datagram: Datagram, bytes: u32 } -> !u32

    fn close_datagram { mut net: Net, datagram: Datagram }
    fn datagram_address { mut net: Net, datagram: Datagram } -> !Address
}
```

`truncated` is `MSG_TRUNC` in `recvmsg`'s flags on Linux and macOS, and `WSAEMSGSIZE` from
`WSARecvFrom` on Windows. On Windows the layer also turns off `SIO_UDP_CONNRESET`, so an ICMP "port
unreachable" for an earlier send doesn't fail the next receive, which is how the POSIX systems
behave, and `SIO_UDP_NETRESET`, the same for one that went too far.

Built, with what building it settled:

- **`family`**, 4 or 6, so that a send to an address of the other version fails with
  `unsupported_address` everywhere, which the systems each report differently.
- **A port is one socket's**: `SO_EXCLUSIVEADDRUSE` on Windows, and no `SO_REUSEADDR` on Linux and
  macOS, where two sockets that set it share a port and its datagrams. A v6 socket is IPv6 only.
- **`bind_datagram_through`** keeps what a socket sends to one interface, by the options of Connecting
  from a source, and fails as that does. Windows and macOS have an option of its own for what goes to a
  group, set as well, without which it left by the system's choice of interface. Linux's and macOS's keep what it receives to it too; Windows'
  doesn't, so there a program that mustn't hear others binds to one of the interface's addresses.
- **A cancelled `receive_from`** took no datagram: the next one gets it.

**Out of scope**, each with its reason: multicast (joining a group names an interface, by index on
some systems and by address on others, and its choice would be an API of its
own), connected UDP sockets (`connect` on a datagram socket only filters senders, which a program does
by comparing `from`), Unix-domain sockets (Windows has no datagram ones, no descriptor passing, and no
abstract names, so a portable API would be TCP's over paths; local IPC between ctxlang programs is
`proc`'s pipes or loopback TCP), raw sockets and ICMP (they need privileges).

## Errors

```
namespace net {
    error refused               // nothing listens there (ECONNREFUSED)
    error reset                 // the peer reset the connection (ECONNRESET)
    error aborted               // the connection ended before accept took it (ECONNABORTED)
    error closed                // a send after the peer, or this end's shutdown, closed sending (EPIPE, ENOTCONN)
    error unreachable           // no route to the network or the host (ENETUNREACH, EHOSTUNREACH, ENETDOWN, EHOSTDOWN)
    error timed_out             // the system gave up: a connect unanswered, keep-alive unanswered (ETIMEDOUT)
    error address_in_use        // listen or bind on a port taken (EADDRINUSE)
    error address_unavailable   // an address that isn't this host's (EADDRNOTAVAIL)
    error unsupported_address   // IPv6 on a host without it, or the reverse (EAFNOSUPPORT)
    error permission_denied     // a port below 1024 without privilege, a firewall's refusal (EACCES, EPERM)
    error too_many_open         // no descriptor or handle left, in the process or the system (EMFILE, ENFILE, ENOBUFS)
    error message_too_large     // a datagram past what the path allows (EMSGSIZE)
    error not_found             // lookup: the name has no address (EAI_NONAME, WSAHOST_NOT_FOUND)
    error lookup_failed         // lookup: the resolver couldn't say, for now (EAI_AGAIN, WSATRY_AGAIN, EAI_FAIL)
    error other{ code: i64 }    // the OS's number: errno, an EAI_ code minus 10000, or a WSA code

    // What the platform's layer may fail with, on every platform: each of its functions declares
    // this set. Open, as proc::Error is.
    type Error = error(refused, reset, aborted, closed, unreachable, timed_out, address_in_use,
                       address_unavailable, unsupported_address, permission_denied, too_many_open,
                       message_too_large, not_found, lookup_failed, other, bad_address, task::cancelled, ..)
}
```

The names say what happened to the connection, not which call failed. Each layer maps its numbers in
one function, as `proc_failed` does: Linux's and macOS's `errno` values differ (`ECONNREFUSED` is 111
and 61), so their numbers are in `sys`; Windows' `WSAE*` values are the same as Winsock's on every
version. `getaddrinfo`'s `EAI_*` codes are a separate space, so `other` gets them shifted out of
`errno`'s range. A server's accept loop should go on after `aborted` (a client gave up while queued)
and pause after `too_many_open`, rather than return; http.md's server does. `ENOTCONN` (macOS's
`shutdown` once the peer has closed) is `closed`, as `EPIPE` is; on Windows `WSAESHUTDOWN` (a send
after this end's shutdown) and `WSAENOTCONN` are `closed`, and `WSAENETRESET` (keep-alive found the
connection dead) is `timed_out`.

## Cancellation

Every blocking call checks the flag first (`task::check`) and fails with `task::cancelled`; then:

| Call | Windows | Linux | macOS |
|---|---|---|---|
| `receive`, `send`, `receive_from`, `send_to` | overlapped `WSARecv`/`WSASend`/`WSARecvFrom`/`WSASendTo` with an event; `WaitForMultipleObjects` on it and the cancel event; asked to stop, `CancelIoEx(socket, &its_overlapped)`, then `WSAGetOverlappedResult` waits for it to complete before the buffer is let go | non-blocking sockets (`SOCK_NONBLOCK`); on `EAGAIN`, `poll` on the socket and the eventfd | as Linux (`O_NONBLOCK` by `fcntl`), with the cancel pipe |
| `accept` | `AcceptEx` into a socket made for it, overlapped, waited on as above; asked to stop, cancelled and the made socket closed; on success `SO_UPDATE_ACCEPT_CONTEXT` | `accept4` on `EAGAIN` after `poll` for readable | `accept`, then `fcntl` |
| `connect` | `bind` to the any-address, then `ConnectEx`, overlapped, as above; on success `SO_UPDATE_CONNECT_CONTEXT` | `connect` gives `EINPROGRESS`; `poll` for writable, then `SO_ERROR` | as Linux |
| `lookup` | `GetAddrInfoExW` with an event and a cancel handle; `GetAddrInfoExCancel` (Name lookup) | checked before only | checked before only |
| `shutdown`, `close`, options, addresses | don't block | | |

What a cancelled call leaves, as internals.md says of any operation (Tasks, Cancellation): **one that completed stands**, and
returns its result; the next call sees the flag. Otherwise:

- A cancelled `receive` received nothing that is lost on Windows (`CancelIoEx` cancels before data is
  copied, or the operation completes and stands) and nothing on POSIX (poll was cancelled, no recv
  ran). The socket is still usable, but a protocol over it is mid-message, so a program normally
  closes it.
- A cancelled `send` may have sent some of the bytes, how many unknown: **the stream's state is
  unknown, and the program closes it** (internals.md, Tasks, Cancellation).
- A cancelled `connect` or `accept` leaves nothing: the socket being connected, or made for AcceptEx,
  is closed by the call.

Windows' operations each have an event of their own, made and closed per call, as `proc`'s pipe
reads do. The cost is two system calls per operation; the Evented backend replaces it (below).

## Timeouts

There are no timeout parameters and no deadlines on sockets. A deadline is the caller's, on every
blocking call it makes, as a cancel is a task's: `task::run_within` runs a function with a
deadline on the calling thread's calls, each of which fails with `task::deadline_passed` once it
has passed (internals.md, Tasks, Deadlines):

```
fn dial { mut net: Net, host: []u8, port: u16 } -> !net::Socket {
    return net::connect_host{ &net, host, port }
}

fn connect_within { mut net: Net, host: []u8, port: u16, nanoseconds: u64 } -> !net::Socket {
    return task::run_within{ cancel = &net, nanoseconds, run = dial{ &net, host, port, _ } }
}
```

It needs no task and no `Threads`: main's thread has a deadline as a task's does. A connect,
accept, receive or send waiting when it passes stops as a cancelled one does (the operation alone
cancelled, and one that completed meanwhile returns its result), and the next call under it fails
at once; once `run_within` returns, no call sees it. Inside another, the earlier holds.

The system's own limits still apply without one: a connect to a silent address fails with `timed_out`
after the system's SYN retries (about 21 s on Windows, about 2 minutes on Linux), and a receive from a
peer that vanished waits until keep-alive, if set, says it is gone.

Considered and rejected: a deadline per socket, as Go has, or a timeout per call. Either is a second
way to stop a call, beside cancellation, for the network's calls alone, with its own interaction
with a cancel, and the tasks' design is that a deadline is a request to stop at a time
(internals.md, Tasks, Decisions, 9 and 12). A deadline on the caller's calls keeps that: it stops
every call a cancel stops (pipes, a child's wait, a sleep, stop's waits, standard input), the same
way, with `cancelled` winning when both hold. It was a task cancelled at the time, until a
server's idle connections showed its cost, a second thread for each waiting call
(serve/PLAN.md, Findings 2).

## TLS

### What it must do

TLS 1.2 and 1.3 (1.0 and 1.1 are refused: RFC 8996), as a client and as a server, over a connected
`net::Socket`: the handshake, with SNI and ALPN; reading and writing; `close_notify`; the server's
certificate checked against the operating system's trust store, or against roots the program gives;
a server's certificate chain and key loaded from PEM; client certificates both ways.

Out of scope, each with its reason:

- **0-RTT data** (TLS 1.3 early data): it can be replayed by an attacker, so it is safe only for
  requests the application knows are idempotent, a judgment `tls` can't make.
- **Client-side session resumption.** In TLS 1.3 a resumed handshake without 0-RTT takes as many
  round trips as a full one, and saves only the server's signature and the client's verification;
  resuming needs a cache shared between connections (a lock, memory, keys by host), which is state
  the API would have to own. A server resumes clients that offer tickets, if its engine does by
  default (OpenSSL and Schannel do).
- **Revocation on Linux.** Windows' and macOS's verifiers check revocation as the OS is configured to;
  Linux has no system revocation service, and online OCSP is slow, leaks what a client visits, and has
  been dropped by browsers and by Let's Encrypt (2025). So on Linux a revoked certificate isn't
  noticed, as with curl's defaults.
- **Skipping verification.** No option turns it off: a test or a private network gives its own roots
  (`Trust::roots`), which is what such a program means. `Trust::deferred` (Deferred checks) moves
  the check to the program, after the handshake, for a certificate it learns to trust from the
  connection itself; it is not a way not to check.
- **DTLS and QUIC**: TLS over datagrams; nothing in `net` or `http` needs them (http.md, HTTP/3).

### The engine

Whatever implements TLS is an **engine**: a state machine over bytes that never touches a socket. It
takes what was received, gives what must be sent, and between them gives and takes plaintext. `tls`'s
public functions do the socket IO through `net`, around the engine:

```
loop:
    engine step (handshake, decrypt, or encrypt)
    → wants to send: net::send its output
    → wants input:   net::receive into its input buffer
    → done:          return
```

So **TLS blocks and cancels exactly as sockets do**: every wait is a `net::receive` or `net::send`,
on every backend, the Evented one included, with nothing for TLS to submit. A cancelled TLS call fails
with `task::cancelled` and leaves the session's state unknown, as a cancelled send does: the program
frees the stream without `close_notify` and closes the socket.

The engine's interface is namespace `tls::engine`, which std/tls/tls.ctx is written over. Its
implementation is std/tls/openssl.ctx (below); the public API knows only this. As built, the
engine keeps the bytes in flight itself (OpenSSL's memory BIOs hold what was received and not yet
used, and what was made and not yet sent), so bytes go in and out by calls of their own rather
than through a buffer each step shares:

```
namespace tls::engine {
    // What a step needs next: nothing, it is done; bytes from the peer (give them, after
    // sending what take has); the operating system's check of the server's chain; or, of
    // decrypt, plaintext it wrote, or the peer's close_notify.
    union Step { done, receive, verify, plain{ len: usize }, closed }
    fn begin { mut tls: os::Tls, ctx: *mut u8, server: bool } -> tls::Error!*mut u8
    fn set_host { mut tls: os::Tls, ssl: *mut u8, host: []u8 } -> tls::Error!
    fn end { mut tls: os::Tls, ssl: *mut u8 }
    fn attach { mut tls: os::Tls, ssl: *mut u8, stream: *mut tls::Stream }   // where verify_by_os keeps its state
    fn give { mut tls: os::Tls, ssl: *mut u8, bytes: []u8 } -> tls::Error!   // what was received
    fn has_output { mut tls: os::Tls, ssl: *mut u8 } -> bool
    fn take { mut tls: os::Tls, ssl: *mut u8, into: []mut u8 } -> usize      // what must be sent
    fn handshake { mut tls: os::Tls, ssl: *mut u8 } -> tls::Error!Step
    fn decrypt { mut tls: os::Tls, ssl: *mut u8, plain: []mut u8 } -> tls::Error!Step
    fn encrypt { mut tls: os::Tls, ssl: *mut u8, plain: []u8 } -> tls::Error!usize
    fn close_notify { mut tls: os::Tls, ssl: *mut u8 } -> tls::Error!
}
```

with configs and identities (`make_client`, `make_server`, `load_identity`, their frees), a
config's counted ALPN names (`make_names`, `hold_names`, `drop_names`), and what a handshake
settled (`chosen_protocol`, `version`, `peer_der`, which fails rather than say "no certificate" when
one can't be written as DER) beside them. `give` fails when the input BIO can't take the bytes,
and `close_notify` when OpenSSL can't make it (after a failed step). A step may leave output
whatever it returns: TLS 1.3 answers a key update while reading, and a failed step leaves its alert.

### OpenSSL

The engine is **OpenSSL 3** on every platform, driven through memory BIOs (`BIO_s_mem`, one for what
was received and one for what must be sent), so it never sees the socket. Its alternatives are under
Decisions, 10.

**The binding**, std/tls/openssl.ctx, namespace `openssl`: about 70 extern fns of libssl and
libcrypto (`TLS_client_method`, `TLS_server_method`, `SSL_CTX_new`, `SSL_new`, `SSL_set_bio`,
`SSL_do_handshake`, `SSL_read_ex`, `SSL_write_ex`, `SSL_get_error`, `SSL_shutdown`, `BIO_read`,
`BIO_write`, `SSL_set1_host`, `SSL_set_alpn_protos`, `SSL_CTX_set_alpn_select_cb`,
`PEM_read_bio_X509`, `PEM_read_bio_PrivateKey`, `SSL_CTX_use_certificate`, `SSL_CTX_use_PrivateKey`,
`SSL_CTX_check_private_key`, `X509_STORE_add_cert`, `ERR_get_error`, and their kin). OpenSSL's macros
(`SSL_set_tlsext_host_name`, `SSL_CTX_set_min_proto_version`, `SSL_CTX_add1_chain_cert`) are `SSL_ctrl`
and `SSL_CTX_ctrl` calls with their constants, since ctxlang reads no headers. Every extern fn takes
`mut tls: os::Tls`, the layer's capability for the engine's libraries, which `Net` includes. The ALPN
selection callback is a `#c_callback` that OpenSSL calls inside `SSL_do_handshake`, on the calling
thread. OpenSSL 3 needs no initialization call, and its contexts (`SSL_CTX`) are safe to share between
threads, which a config is (The API). Built so: OpenSSL's `long` is 32 bits on Windows and 64
elsewhere, so a `long` argument is declared `i64`, of which Windows reads the low half, and a
`long` result `i32`, the half every platform sets; its errors are a queue per thread, so a step and
the reading of its error are one engine call, made by one thread under the stream's lock. Handles
are `*mut u8`, held in opaque types (The API, Built), since an integer can't become a pointer.

**Settings**: the minimum version is TLS 1.2 (`SSL_CTX_set_min_proto_version`), so 1.0 and 1.1 are
refused; cipher suites and groups are OpenSSL's defaults, which are its maintainers' current judgment
and change with its releases; renegotiation is refused (`SSL_OP_NO_RENEGOTIATION`); compression is off
(OpenSSL's default); 0-RTT is never sent or accepted.

**Libraries, per platform**, each named by the layer's `os::Tls` (Language and driver change):

| Platform | Linked | From |
|---|---|---|
| Windows | `libssl.a`, `libcrypto.a` static, then `crypt32`, `ws2_32`, `bcrypt` (what a static libcrypto needs, and crypt32 for the verifier; its `user32` and `advapi32` the C compiler links into every program, and the `gdi32` its pkg-config names nothing linked needs) | MSYS2's OpenSSL 3.5 (`mingw64/lib`, in the C compiler's own path: this repository's G:/Dev/msys64/mingw64 has both archives) |
| Linux | `libssl.so.3`, `libcrypto.so.3`, as `-l:libssl.so.3 -l:libcrypto.so.3` | the distribution's OpenSSL 3, so its security updates apply; the `-l:` form needs no development package |
| macOS | `libssl.a`, `libcrypto.a` static, and the Security and CoreFoundation frameworks for the verifier | Homebrew's `openssl@3` (below) |

Static on Windows and macOS, so an executable needs no DLL or dylib beside it (about 6 MB; OpenSSL's
Apache 2.0 licence asks only for its notice); there, OpenSSL's security fixes reach a program when it
is rebuilt with a newer OpenSSL. macOS ships no OpenSSL a program may link: its `/usr/lib/libssl.dylib`
aborts a program that loads it.

**macOS's archives** are Homebrew's `openssl@3`. The driver looks for an archive in `CTX_LIB_PATH`'s
directories first, then in the C compiler's paths, then in the directories the `#c_link` names
(`dirs`): the layer's `os::Tls` names Homebrew's two standard prefixes, `/opt/homebrew/opt/openssl@3/lib`
(Apple silicon) and `/usr/local/opt/openssl@3/lib` (Intel), whose `opt` links Homebrew keeps whether or
not a formula is linked into the prefix. So `brew install openssl@3` is all a Mac needs, and
`CTX_LIB_PATH` covers an OpenSSL elsewhere (MacPorts, a build of one's own). A missing archive fails
the link naming `libssl.a` and these places. The driver never builds OpenSSL.

**Trust.**

- **Linux**: OpenSSL verifies, with the distribution's paths (`SSL_CTX_set_default_verify_paths`, which
  takes the distribution's OpenSSL's directory and honours `SSL_CERT_FILE` and `SSL_CERT_DIR`), and
  the host with `SSL_set1_host`.
- **Windows**: the chain OpenSSL received is checked by Windows, in OpenSSL's verify callback
  (`SSL_CTX_set_cert_verify_callback`): the certificates go into a memory store
  (`CertOpenStore`, `CertAddEncodedCertificateToStore`), then `CertGetCertificateChain` and
  `CertVerifyCertificateChainPolicy` with `CERT_CHAIN_POLICY_SSL` and the host name. Not OpenSSL's
  `org.openssl.winstore:` store (3.2 and later, present in MSYS2's build), which reads the ROOT store as
  it is: Windows adds roots to it on demand, while building a chain that needs them (automatic root
  update), so a fresh machine's store lacks roots that every Windows program trusts. As built:
  the leaf must have serverAuth (or clientAuth, for a client's certificate) as its extended key
  usage; revocation is checked for every certificate but the root
  (`CERT_CHAIN_REVOCATION_CHECK_CHAIN_EXCLUDE_ROOT`), and a revocation server that can't be
  reached or doesn't know the certificate doesn't fail it, only one that says it is revoked
  (`CERT_CHAIN_POLICY_IGNORE_ALL_REV_UNKNOWN_FLAGS`), as Schannel's clients and browsers do; a name
  that isn't ASCII is `wrong_host` before Windows is asked, since no certificate's DNS name is.
- **macOS**: the same callback with Security.framework: `SecCertificateCreateWithData` for each
  certificate, `SecPolicyCreateSSL` with the host, `SecTrustCreateWithCertificates`,
  `SecTrustEvaluateWithError`, so the keychain's roots and the user's trust settings apply.
- **`Trust::roots`**, everywhere: OpenSSL verifies against only the given certificates, in a store of
  the config's own, and the host with `SSL_set1_host`; the OS isn't asked.

The verifiers are the layers' (declared by every layer; Linux's say "OpenSSL's own"), since they
are the systems' APIs. This is what Go and `rustls-platform-verifier` do.

As built, a layer's verifier takes the chain as DER, leaf first, and fails with tls's errors,
`other` with the system's code for what tls has no name for but the system's own failures:

```
namespace os {
    const TLS: bool                     // false in the interpreter alone
    const TLS_VERIFIER: bool            // true on Windows and macOS; Linux's verifier is OpenSSL's
    fn tls_unsupported {}               // stops the run in the interpreter; nothing elsewhere
    // A client's chain, which a server checks: on the calling thread, fetching nothing.
    fn tls_verify_client { mut tls: Tls, chain: [][]u8 } -> tls::Error!
    // A server's chain for `host`: on another thread, waited for cancellably.
    fn tls_verify_server { mut tls: Tls, mut cancel: task::Cancel, chain: [][]u8, host: []u8 } -> tls::Error!
}
```

**A server's chain is checked cancellably.** The system may fetch from the network to check it
(Windows' missing intermediates and on-demand roots, revocation; macOS's alike), and no system
call that does can be cancelled. So the handshake doesn't wait for it inside a step: the verify
callback keeps the chain (OpenSSL's DER copies) and the name the session must be for (from the
verification's parameters, where OpenSSL copies the session's: `X509_VERIFY_PARAM_get0_host`, or
`get1_ip_asc` for an address) in the stream, through the session's ex_data, and suspends the
handshake (`SSL_set_retry_verify`, then 1), whose step then gives `Step::verify` (OpenSSL 3.0's
`SSL_ERROR_WANT_RETRY_VERIFY`). The stream has `tls_verify_server` check it, which copies the
chain and the name into a job of its own and runs the check on another thread (Windows' pool,
`TrySubmitThreadpoolCallback`; a detached pthread on macOS), waiting for it as a socket's call
waits, with the task's cancel object and the thread's deadline (`await_handle`; poll of a pipe the
check writes to). A cancel or a deadline ends the wait, and the handshake, with `cancelled` or
`deadline_passed`; the check goes on alone, and whichever of the two ends last frees the job.
Otherwise the handshake's next step calls the callback again, which gives what was found: a chain
refused sets the `X509_V_ERR` that decides the alert the peer is sent, and the handshake fails
with what the system found, kept in the stream, not with what the `X509_V_ERR` maps back to.
Windows bounds each fetch of a server's chain too (`dwUrlRetrievalTimeout`, 10 s, and revocation's
in all, `CERT_CHAIN_REVOCATION_ACCUMULATIVE_TIMEOUT`), so an abandoned check ends.

**A client's chain fetches nothing.** A client chooses the URLs its certificate names (AIA, CRL,
OCSP), and a server that fetched them would wait as long as each takes, a thread held per
connection. So a server's `Trust::system` checks a client's chain on the calling thread with what
the system has cached: Windows with `CERT_CHAIN_DISABLE_AIA`, `CERT_CHAIN_CACHE_ONLY_URL_RETRIEVAL`
and `CERT_CHAIN_REVOCATION_CHECK_CACHE_ONLY`, macOS with `SecTrustSetNetworkFetchAllowed` false. A
client whose chain needs a fetch is `untrusted`. OpenSSL can't suspend a server's handshake to
verify (its retry is a client's alone), which this makes unneeded.

A server's chain with no name to check it for (its address's text couldn't be had) is
`wrong_host`, never checked without one. Windows' `CERT_E_REVOKED`, beside `CRYPT_E_REVOKED`, is
`revoked`.

**Memory.** OpenSSL allocates its sessions and contexts with `malloc`, outside any allocator of the
program's, as the layers' C does for `proc`. A stream's buffer, the caller's, is what moves bytes
between the socket and the BIOs.

### The API

```
namespace tls {
    // What this end trusts to vouch for the peer's certificate.
    union Trust {
        system,                         // the operating system's trust store and verifier
        roots{ pem: []u8 },             // only these CA certificates, PEM: a private CA, or a test's
        pinned{ fingerprint: [32]u8 },  // only this certificate, by its SHA-256 (Pinned certificates)
        deferred,                       // any certificate, which the program checks itself (Deferred checks)
    }

    // A certificate chain, leaf first, and its private key, loaded for the engine. PEM.
    type Identity
    fn load_identity { mut net: Net, chain_pem: []u8, key_pem: []u8 } -> !Identity
    fn free_identity { mut net: Net, identity: Identity }

    // What a client's sessions share: made once, used by many connections and tasks at once
    // (the engine's context is safe from many threads), freed when none uses it.
    type ClientConfig
    struct ClientOptions {
        trust: Trust = Trust::system,
        protocols: [][]u8 = [],         // ALPN names, in this end's preference
        identity: ?Identity = null,     // a client certificate, for a server that asks
    }
    fn make_client_config { mut net: Net, options: ClientOptions } -> !ClientConfig
    fn free_client_config { mut net: Net, config: ClientConfig }

    type ServerConfig
    struct ServerOptions {
        identity: Identity,
        protocols: [][]u8 = [],         // ALPN names, in this end's preference; a client offering none of them fails with alert
        clients: ?Trust = null,         // ask clients for a certificate, and require one this trusts
    }
    fn make_server_config { mut net: Net, options: ServerOptions } -> !ServerConfig
    fn free_server_config { mut net: Net, config: ServerConfig }

    // A TLS session over a connected socket. Zero is no session. It doesn't own the socket.
    type Stream

    // At least this many bytes for a stream's buffer: a record each way, at its largest.
    const BUFFER: usize = 36864

    // The handshake, as the client: `host` is sent as SNI and the certificate must be for it;
    // an IP address's text checks the certificate's IP entries and sends no SNI.
    fn begin_client { mut net: Net, mut stream: Stream, socket: net::Socket, config: ClientConfig, host: []u8, buffer: []mut u8 } -> !

    // The handshake, as the server.
    fn begin_server { mut net: Net, mut stream: Stream, socket: net::Socket, config: ServerConfig, buffer: []mut u8 } -> !

    // Reads at most into.len bytes of plaintext. 0 once the peer has sent close_notify. A
    // connection that ends without it fails with truncated.
    fn read { mut net: Net, mut stream: Stream, into: []mut u8 } -> !usize

    // Writes all of `bytes`, in records of at most 16 KiB.
    fn write { mut net: Net, mut stream: Stream, bytes: []u8 } -> !usize

    // Sends close_notify, as a writer: later writes fail with net::closed; the stream may still
    // be read until the peer's close_notify.
    fn finish { mut net: Net, mut stream: Stream } -> !

    // finish, then free. The socket stays open: the caller closes it.
    fn close { mut net: Net, mut stream: Stream } -> !

    // Frees the session without a word to the peer: after an error or a cancel, whose state is
    // unknown. The caller closes the socket.
    fn free { mut net: Net, mut stream: Stream }

    // The ALPN name both ends chose, empty if none; the version (12 or 13); the peer's
    // certificate's DER, empty if it sent none.
    fn get_protocol { stream: Stream } -> []u8 from stream
    fn get_version { stream: Stream } -> u8
    fn get_peer_certificate { stream: Stream } -> []u8 from stream
}
```

**Buffers are the caller's**, as everywhere in std: a stream's `buffer`, at least `BUFFER` bytes, holds
what was received in its first half and what is sent in its second. A stream doesn't allocate in ctxlang; the engine's library
allocates its own session (OpenSSL's `malloc`).

**Configs are made once.** Loading the trust store and parsing certificates is the expensive part of
TLS, so it is a config's, made once and shared by every stream: a server makes one `ServerConfig`, a
client one `ClientConfig` per kind of trust. Freeing one while streams use it is safe, as built:
OpenSSL counts its context's users, and a config's ALPN names, which the server's selection reads
in each handshake and a client checks the server's choice against, are counted too, held by the
config and by each stream begun with it.

**One reader and one writer.** A stream may be read by one task while another writes it (or
finishes it): the engine runs only under the stream's lock, and the socket IO between engine
steps doesn't hold it, so a reader blocked in `net::receive` doesn't block the writer. This is what
WebSocket needs (http.md). As built:

- **A writer owns its records until they are on the socket.** It holds a second lock, `sending`,
  from making its first record until its last is sent, each record made and sent before the next,
  so `write` returns once its bytes are sent, and fails if they couldn't be. A reader sends only
  what reading made (a key update's answer), and only when no writer is sending: it never waits
  for `sending`, since a writer's send may be waiting for the peer to read, and the peer for this
  reader. Whoever lets `sending` go looks again for bytes made meanwhile, and sends them. (First
  built, any task drained the engine's output under `sending`, and a reader could take a
  writer's record between its making and its sending: the writer then returned before its bytes
  went, and the reader blocked in a send meant to be the writer's.)
- **Ending a stream another task is inside is safe.** read, write and finish count themselves in
  and out under the lock. `free` (and `close`, which is `finish` then `free`) marks the stream
  dropped; the other task's call fails with `net::closed` at its next step (after every receive
  and send it looks), and the last user out frees the session. A reader waiting in
  `net::receive` sees it once the receive returns: to stop it at once, a program cancels its
  task. The mutexes are never destroyed, since another task may hold one; neither needs freeing on
  any platform (an SRW lock; a default pthread mutex), and their memory is the stream's.
- **`finish` sends close_notify without freeing**, so a writer can end its direction while the
  reader goes on to the peer's close_notify.

Two readers, or two writers, at once are the program's error. Since `read` and `write` take the
stream as `mut`, two tasks share it through a pointer to memory both reach (spec §3.1, rule
6), as the mixer's device is shared.

**Server name.** `begin_client`'s `host` is required and is the name verified: `Trust::roots` checks
the name too, so a test's certificate is for `localhost` or `127.0.0.1`.

**Errors.**

```
namespace tls {
    error untrusted                 // the chain reaches no root this end trusts, or isn't the pinned certificate
    error wrong_host                // the certificate isn't for `host`
    error expired                   // a certificate of the chain is outside its dates
    error revoked                   // the OS's verifier found one revoked (Windows, macOS)
    error bad_certificate           // malformed, or a key or signature the engine doesn't take
    error incompatible              // no version, cipher suite or group both ends have
    error alert{ code: u8 }         // the peer ended the handshake or session with this alert (RFC 8446 §6)
    error protocol                  // the peer broke the protocol: a malformed record, a failed MAC
    error truncated                 // the connection ended without close_notify
    error bad_pem{ at: usize }      // load_identity, Trust::roots: not PEM, or not what it should hold
    error key_mismatch              // load_identity: the key isn't the leaf certificate's
    error other{ code: i64 }        // the engine's own code

    type Error = error(net::Error, untrusted, wrong_host, expired, revoked, bad_certificate, incompatible,
                       alert, protocol, truncated, bad_pem, key_mismatch, other, ..)
}
```

An engine's errors map to these in its binding: OpenSSL's verify results (`X509_V_ERR_*`) and Windows'
and macOS's chain statuses to the first five, `SSL_R_*` reasons to the rest. As built, from the
first error OpenSSL queued for the failed step: a refused chain is its verify result's error; a
reason of `SSL_AD_REASON_OFFSET` (1000) and more is `alert` with the rest; an end of input without
close_notify (`SSL_R_UNEXPECTED_EOF_WHILE_READING`, or the socket's receive giving 0) is
`truncated`; nothing in common (no shared cipher, group, signature algorithm, version or ALPN
protocol) is `incompatible`; a client that didn't send the certificate a server asked for
(`SSL_R_PEER_DID_NOT_RETURN_A_CERTIFICATE`) is `untrusted`, a chain that reaches no root since there
is none; libssl's other reasons are `protocol`; anything else is `other` with OpenSSL's code.
`bad_pem`'s `at` is where reading stopped: the start of the block that couldn't be read, or 0 for a
key, which is read whole.

### Using it

```
fn fetch_banner { mut net: Net, config: tls::ClientConfig, host: []u8, into: []mut u8 } -> !usize {
    let socket = try net::connect_host{ &net, host, port = 443 }
    defer net::close{ &net, socket }
    let mut buffer: [36864]u8
    let mut stream: tls::Stream
    try tls::begin_client{ &net, &stream, socket, config, host, buffer = buffer[..] }
    _ = tls::write{ &net, &stream, bytes = "HEAD / HTTP/1.0\r\n\r\n" } iferr err{ error } {
        tls::free{ &net, &stream }
        return error
    }
    let n = tls::read{ &net, &stream, into } iferr err{ error } {
        tls::free{ &net, &stream }
        return error
    }
    tls::close{ &net, &stream } iferr {}
    return n
}
```

### Pinned certificates

A program that makes its own certificate, as zultree's server does (zultree/DESIGN.md, 5.4), has no
CA and no name to be checked against: its clients take exactly that certificate, which they
learned some other way (zultree's pairing). So:

```
namespace tls {
    // In Trust: only the certificate whose SHA-256 (of its DER) this is.
    pinned{ fingerprint: [32]u8 }

    // A new P-256 key and a certificate for it, signed by it, as PEM into the caller's buffers.
    const MADE_CERTIFICATE: usize = 1024
    const MADE_KEY: usize = 512
    const MOST_DAYS: u32 = 700000
    struct MadeCertificate { certificate: usize, key: usize }   // how many bytes of each
    fn make_certificate { mut net: Net, name: []u8, days: u32, certificate: []mut u8, key: []mut u8 } -> Error!MadeCertificate

    // A certificate's fingerprint: of its DER (get_peer_certificate's), of its PEM, or of the one
    // a loaded identity serves.
    fn compute_fingerprint { der: []u8 } -> [32]u8
    fn compute_fingerprint_pem { pem: []u8 } -> Error![32]u8
    fn compute_identity_fingerprint { mut net: Net, identity: Identity } -> Error![32]u8
}
```

- **What a pin checks**: that the peer's certificate (the leaf it sends) is the one whose SHA-256 is
  the pin, and nothing else: no chain, signer, name, date, key usage or revocation. The handshake
  still checks that the peer holds the certificate's key (its CertificateVerify), so a pin can't
  be passed by a peer that only has a copy of the certificate. It is OpenSSL's verify callback
  (`SSL_CTX_set_cert_verify_callback`) in place of any verification, on every platform, so on
  Windows and macOS the operating system's verifier is never asked.
- **`host` with a pin** is what it is otherwise but for the check: a name is sent as SNI, an
  address's text sends none, and either must be a name or an address's text (anything else is
  `wrong_host` before the handshake), but the certificate isn't checked for it. zultree passes
  the address it connects to.
- **Another certificate** is `untrusted`, as a chain that reaches no root is: the peer is sent
  bad_certificate (42) (`X509_V_ERR_CERT_REJECTED`). A pin is a `Trust`, so a server takes clients
  by one too (`ServerOptions`' `clients`); a client refused so sees the server's alert at its
  first read in TLS 1.3, as with any `clients`.
- **The pin is a config's**, kept with its ALPN names in the counted block a config shares with its
  streams (`Shared`), which the callback reads, so that a config may be freed while a stream's
  handshake still checks against it.
- **`make_certificate`**: a P-256 key (`EVP_PKEY_generate`) and an X.509 v3 certificate for it,
  signed by it with SHA-256 (`X509_sign`), whose subject and issuer are `name` as a CN (1 to 64
  bytes of UTF-8), valid from now for `days` days (1 to `MOST_DAYS`, about 1900 years), with a
  random 63-bit serial and no extensions: it names no host, so `Trust::roots` never takes it (it
  checks names, never a CN), only a pin. The certificate is PEM, the key PKCS #8 PEM, unencrypted
  (`PEM_write_bio_X509`, `PEM_write_bio_PrivateKey`): `load_identity` loads them, and so does
  Python's `ssl`. Buffers shorter than `MADE_CERTIFICATE` and `MADE_KEY` panic, as do a name or
  days out of bounds; OpenSSL's failures are `other`. The serial is 63 random bits, a positive
  INTEGER of at most 8 bytes (RFC 5280, 4.1.2.2), drawn again if 0.
- **The key is a secret**: a program that keeps it in a file writes it with `fs::write_private`
  (spec §17, fs), which creates a file only its owner may open: 0600 on POSIX, and on Windows a
  protected DACL whose one entry is its owner's (Owner Rights). A file already there fails with
  `exists`, so one with other permissions is never written to; a program replacing its key writes
  a new file and renames it over the old one. Otherwise another user of the machine could read
  the key and be the server its pin names.
- **Which fingerprint**: `compute_identity_fingerprint` is the SHA-256 of OpenSSL's DER of the
  certificate an identity serves, the bytes a peer's `get_peer_certificate` gives, so a server
  shows and pins that one (zultree's server: of the identity it loaded). `compute_fingerprint_pem`
  is pure, as `sha256` is, and runs in the interpreter: it hashes the bytes the first
  `CERTIFICATE` (or `X509 CERTIFICATE`, which OpenSSL reads too) block's base64 stands for, lines
  ended by CR, LF or CRLF (RFC 7468, 3). OpenSSL reads a block differently from its bytes when
  they hold more than the certificate (it ignores the rest) or a length in more bytes than DER's
  (it writes it anew), and would serve a certificate of another fingerprint, so such a block is
  `bad_pem`: its bytes must be one DER SEQUENCE, its length in the fewest bytes, and nothing after
  it. What's inside isn't parsed: a certificate whose inner encoding isn't DER can still be served
  with another fingerprint than its PEM's, which fails closed (the pin is refused), and is why a
  program pins what `compute_identity_fingerprint` gives. No such block, or text in it that isn't
  padded base64 (spaces and line breaks aside) or that DER, is `bad_pem` at the block's start, or
  0 for none. A fingerprint's text is the program's: zultree writes it as 43 characters
  of URL-safe base64 without padding (`base64::encode` with `Alphabet::url` and `pad = false`).
- **SHA-256, HMAC-SHA256 and PBKDF2-HMAC-SHA256** are std's `sha256`, in ctxlang, pure, as `sha1`
  is (spec §17), not OpenSSL's: they need no `Net` and run in the interpreter and while compiling.
  PBKDF2 makes each round's two hashes from the key's inner and outer states, made once, with
  the message laid out as words: 200,000 rounds take about 230 ms compiled (`-O1`, on the machine
  this was built on). It reads its salt once, before writing, so `salt` and `into` may share
  bytes; it makes at most 2^32 - 1 blocks (`MOST_DERIVED` bytes) and refuses more before writing,
  and a hash takes at most 2^61 - 1 bytes (`MOST_BYTES`), whose length in bits its padding writes
  as a u64: more panics rather than wrap.

### Deferred checks

A pin is learned once, and a program may have to learn it over the connection it will pin: zultree's
device pairing with a code typed by hand (zultree/DESIGN.md, 5.4) knows no fingerprint before it
connects. It takes the certificate it is shown, proves the code over that certificate's
fingerprint, checks the server's proof over the same, and only then keeps the fingerprint as its
pin: a certificate a machine in the middle shows fails the proofs, since the proofs name it. So:

```
namespace tls {
    // In Trust: any certificate the peer holds the key of; the program checks it after the
    // handshake, by get_peer_certificate, before it trusts the peer.
    deferred
}
```

- **What it checks**: that the peer sent a certificate and holds its key (the handshake's
  CertificateVerify), and nothing else: no chain, signer, name, date, key usage or revocation. It is
  OpenSSL's verify callback in place of any verification, as a pin's is, so on Windows and macOS the
  operating system's verifier is never asked. A peer that sends no certificate is `untrusted`; a
  server asking clients for one with it (`clients`) requires one, as with any trust.
- **The program's check comes after**: until the program has checked the certificate
  `get_peer_certificate` gives (zultree: its fingerprint, through the proofs), the peer is anyone.
  Nothing in `tls` holds the stream back until then, since what the program checks it with may
  itself be what it sends and reads over the stream (zultree's proofs); a program sends nothing
  secret before it has checked. Once it has, it pins the fingerprint (`Trust::pinned`) for every
  later connection.
- **Why not an option to skip checking**: a program that turns verification off and never checks
  is the mistake that "no option turns it off" stops. `deferred` names the program's duty in the
  trust it chooses, and gives it what it needs to do it: the peer's certificate, the one whose key
  the handshake proved.
- **`host`** is as with a pin: sent as SNI for a name, never checked against the certificate.

### Built

Order of work 9 to 11, as declared above but for what building settled:

- **A module**, std/tls/: api.ctx, the contract; tls.ctx, the API over `tls::engine`; openssl.ctx,
  the engine and the binding, which code outside it can't name. std's folders are its modules
  only (spec §17, rule 1), so the design's std/tls.ctx beside std/tls/openssl.ctx couldn't be.
- **Opaque types**: `Identity`, `ClientConfig`, `ServerConfig` and `Stream` are `type`s whose
  zero is none, not structs of a `u64` handle: they hold OpenSSL's pointers, which an integer
  can't be made into, and nothing outside has a use for their fields. An identity is a stack of
  its certificates and its key; a config, which an identity is copied into, may outlive it.
- **`get_protocol`, `get_version`, `get_peer_certificate`**, since `protocol` is also an error of
  tls's, and a fn's name is a verb. The peer's DER is OpenSSL's copy, made when the handshake ends
  and freed with the session, since the getters take no capability to make one.
- **`begin_client` and `begin_server` free the session when they fail**, after sending the alert
  the engine made as far as the socket takes it, so the caller only closes the socket, as Using it
  does. `close` sends close_notify and doesn't wait for the peer's; one that can't be made or sent
  fails `close`, which frees the session all the same.
- **A client's certificate refused in TLS 1.3** fails the client's first read, not its handshake,
  which ends before the server has checked it: with the server's alert, certificate_required (116)
  from OpenSSL's servers and Python's.
- **ALPN**: a config's names are kept in OpenSSL's memory, counted (Configs are made once), for
  the selection callback, which picks the server's first that the client offered; a client
  offering only others is refused with no_application_protocol (120), and the server fails with
  `incompatible`. A client whose server chose a name it didn't offer fails with `incompatible`.
- **A name** is at most 253 bytes of dot-separated labels of letters, digits and hyphens, sent as
  SNI and checked with `SSL_set1_host`, with `X509_CHECK_FLAG_NO_PARTIAL_WILDCARDS` and
  `X509_CHECK_FLAG_NEVER_CHECK_SUBJECT`: a wildcard matches only a whole label, and a subject's CN
  is never a name. Anything else is `wrong_host` before the handshake: a leading dot, which
  OpenSSL would match with any name below it, a `*`, a trailing dot. An address's text is checked
  with `X509_VERIFY_PARAM_set1_ip` and sends no SNI.
- **PEM** is read with a passphrase callback that gives none, so an encrypted key or certificate
  block is `bad_pem`; OpenSSL's own would ask on the terminal.
- **Sessions**: a server's are resumed under one session id context (`SSL_CTX_set_session_id_context`,
  which OpenSSL requires of a server that asks for certificates). A server with `clients` issues
  no tickets, TLS 1.3's (`SSL_CTX_set_num_tickets` 0) or TLS 1.2's (`SSL_OP_NO_TICKET`: a 1.2
  ticket is the session itself, kept by the client, which neither of the others stops), and keeps
  no cache, so every connection's certificate is checked; a client offering a session from
  elsewhere gets a full handshake. (First built without `SSL_OP_NO_TICKET`, a TLS 1.2 client
  resumed its session, and skipped the check.)

## The Evented backend

Built after this; the API above doesn't change for it. Each layer has one place where a socket call
waits: on Windows the function that waits for an overlapped operation and cancels it (`net_finish`,
as `finish` is for pipes), on POSIX the one that polls a descriptor with the cancel object (`net_ready`, as `ready` is for pipes).
Evented replaces those two, and the lookups:

- **Windows, IOCP.** Every socket is associated with the process's one completion port when it is
  made (`CreateIoCompletionPort`), with `FILE_SKIP_COMPLETION_PORT_ON_SUCCESS`, so an operation that
  completes at once returns without a trip through the port. One port for the process, not one per
  loop: a socket accepted on one loop's fiber is often handed to a task on another, and a handle can be
  associated with one port only, forever. Each loop's thread dequeues completions, and one whose
  `OVERLAPPED` belongs to another loop's fiber is handed to that loop. The overlapped calls are those
  of the Threaded backend without the event; a cancelled one is `CancelIoEx` with its `OVERLAPPED`, as
  now. `GetAddrInfoExW` with a completion routine, run on the loop's thread in an alertable wait.
- **Linux, io_uring.** `IORING_OP_ACCEPT`, `CONNECT`, `RECV`, `SEND`, `RECVMSG`, `SENDMSG`, cancelled
  with `IORING_OP_ASYNC_CANCEL`. `getaddrinfo` runs on the blocking threads behind the loop.
- **macOS, kqueue.** `EVFILT_READ` and `EVFILT_WRITE` on the non-blocking descriptors, as poll is now;
  a cancel deletes the filter. `getaddrinfo` on the blocking threads.
- **TLS** needs nothing: its waits are net's.

The Threaded backend leaves room for this by keeping the waits in those few functions, by making every
socket non-blocking or overlapped from the start, so the functions that make sockets don't change, and
by keeping the event per operation inside the layer, where no caller sees it.

## The interpreter

Networking is not supported there, as files and other programs aren't: std/os/interp's `os::` socket
and lookup functions stop the run with "not supported by interp: the network". Its `os::TLS` is
false, and every function of `tls` checks it first, as `task::start_concurrent` checks
`os::CONCURRENT`, so the interpreter stops before an OpenSSL call, including `make_client_config` and
`load_identity`, which don't touch a socket. Addresses, `parse_address` and `from_literal` are pure and run there.

## Testing

Tests are cases of the suite (tests/README.md): the runner builds each program with native
ctxc and runs it; a peer, when one is needed, is a helper program the case builds
(tests/helpers/child.ctx, the `Proc` cases' pattern). Every test listens on `127.0.0.1` or `::1`, port 0, so tests run at once
without colliding, and passes the port to its peer on the command line or through standard output.

1. **Loopback in one program**: a listener, an accept task and a client task (`start_concurrent`),
   echoing, both ways, 1 MiB each way at once (more than the socket buffers, so `send` waits);
   `shutdown{ send }` making the peer's receive return 0; `peer_address` and `local_address`; IPv6 on
   `::1` (skipped when the host has no IPv6, which `listen` tells by `unsupported_address`); UDP to
   itself, with a datagram longer than the buffer giving `truncated`.
2. **Python peers**: a Python echo server (`socket`) that a ctxlang client talks to, and the reverse;
   a Python server that resets (`SO_LINGER` 0, then close) giving `reset`; connect to a closed port
   giving `refused`; listen twice on one port giving `address_in_use`.
3. **Cancellation**, each followed by a second blocking call that must not see a stale cancel: an
   `accept` with no client; a `receive` from a peer that sends nothing; a `send` to a peer that doesn't
   read (blocked once the buffers are full); a `connect` that hangs, to 192.0.2.1 (TEST-NET-1, which
   no host answers; the test is skipped where it fails at once with `unreachable`, a host without a
   default route); a `lookup` in a task already asked to stop (its check before, everywhere). Each
   ends with `task::cancel` returning `cancelled` within a second. A lookup cancelled while Windows
   is still resolving can't be produced reliably (a test can't make the configured DNS servers
   slow), so `GetAddrInfoExCancel`'s path is covered by Testing 6.
4. **A group's server** as in TCP, A server: 50 clients at once against an accept loop with a
   handler per connection, then cancelling the server's task, which must end every handler.
5. **TLS** against Python's `ssl`: a Python TLS server with checked-in test certificates
   (tests/data/tls: a test CA, a server certificate for `localhost` and `127.0.0.1`, one expired, one
   for another name, one from a CA nobody trusts, and a client certificate, made by a script with the
   `openssl` command and valid for 100 years, the expired one excepted); a ctxlang client with
   `Trust::roots` giving each error; a ctxlang server and a Python client; ALPN chosen both ways;
   close_notify both ways and `truncated` when the Python end closes without it; a client
   certificate required and missing; a cancelled handshake; one reader and one writer task on one
   stream.
6. **Not tested automatically**: `Trust::system` against public servers (a test that fetches from a
   well-known HTTPS host runs only with `CTX_TEST_NETWORK=1`, by hand, on each platform: it is the only
   test of Windows' on-demand roots and macOS's keychain, and it also cancels a lookup of a fresh
   random name under a real domain 1 ms after it starts, on Windows); keep-alive's timing (minutes); the systems'
   own connect timeouts; behaviour under memory or descriptor exhaustion beyond `too_many_open` with a
   lowered `ulimit -n` on Linux.

Built for TCP, in tests/cases/Net:

- `tcp_loopback`: Testing 1's TCP cases, and `refused` and `address_in_use`, which need no Python
  peer. Its IPv6 line says `echoed`, or that the host has no IPv6.
- `tcp_python_peers`: Testing 2's Python peers, tests/helpers/net_peer.py, which the program starts
  as `python net_peer.py MODE`, found on PATH (the case `needs: python`); a server peer prints its
  port as its first line.
- `tcp_cancellation`: Testing 3's TCP cases. Windows' loopback takes tens of MiB from a send that
  no peer reads before it waits, so the blocked send is a loop of sends that goes on until one waits.
- `tcp_every_layer`: every layer's TCP built from any machine, the C for Linux and macOS compiled
  as far as its syntax and types (`cc -fsyntax-only`), and `ws2_32` linked on Windows only by a
  program that takes `Net`.
- `tcp_group_server`: Testing 4, TCP's server above with an echoing `serve_requests`: 50
  clients at once, each keeping its connection open, then the server's task cancelled, which ends
  every handler, each closing its socket.

Built for TLS, in tests/cases/Net, with the certificates of tests/data/tls, which
tests/data/tls/make.sh made with the `openssl` command (3.4 or later) and which are checked in:

- `tls_python_peers`: Testing 5 against Python's `ssl`, tests/helpers/tls_peer.py: a ctxlang client
  of Python's servers, by name and by address, ALPN chosen by the server, `untrusted`,
  `wrong_host` (a name and an address), `expired`, `truncated`, a client certificate given and
  missing (`alert{ code = 116 }` at the first read); a ctxlang server for Python's clients, ALPN
  chosen by the server's preference, none in common (`incompatible`, and Python's handshake fails
  with no_application_protocol), a client certificate required, given and missing (`untrusted`),
  a client that finishes sending without close_notify (`truncated`), and a client reconnecting
  with its session, resumed by a server that asks for no certificate and not by one that does.
  Python's client reports the alert it was sent through OpenSSL's message callback. close_notify
  goes both ways.
- `tls_loopback`: what loading fails with (`bad_pem`, its `at`, `key_mismatch`, an encrypted key
  or certificate block); no ALPN name in common (`alert{ code = 120 }`); a server's config freed
  while its stream's handshake waits; a ctxlang server
  and client, one task writing 1 MiB while another reads its echo; `Trust::system`, which doesn't
  know the test CA, refusing it (`untrusted`, the server seeing unknown_ca): on Windows, the only
  automatic test of the layer's verifier; a cancelled handshake, the next one, and one past its
  deadline.
- `tls_every_layer`: every layer's TLS built from any machine, the C for Linux and macOS compiled as
  far as its syntax and types, each layer's libraries named, OpenSSL linked by no program that
  takes `Net` but uses no TLS, and the interpreter refusing TLS.
- `tls_shared_stream`: a stream freed by its reader while its writer waits in a send under
  backpressure, and closed by its writer while its reader waits; `close` after a failed read.
- `tls_names`: the host names a client accepts and refuses.
- `tls_pinned` (Pinned certificates): a made certificate served by Python and by ctxlang, its
  identity's fingerprint its PEM's, and made serials; a client pinning it by name and by address;
  another certificate than the pinned one (`untrusted`, the peer sent bad_certificate), and
  another leaf with the pinned one after it in its chain; pinned certificates that are expired,
  for another name and from a CA nobody trusts, each taken; a pinned config freed during its
  handshake; a server that takes clients by a pin, the pinned one, another, and another with the
  pinned one after it. `tls_python_peers` has TLS 1.2 resumption with and without `clients`.
- `tls_deferred` (Deferred checks): a client of `Trust::deferred` taking two made certificates,
  served by ctxlang, and Python's test certificates that are expired, for another name and from a
  CA nobody trusts, the peer's certificate in each the one served (its fingerprint); a server whose
  `clients` is `deferred` taking a made client certificate, whose fingerprint it sees, and
  refusing a client without one.
  Run on Windows (where the OS's verifier, which would refuse all three, isn't asked) and Linux.
  tests/cases/StdLib/sha256 (compiled and interpreted) and pbkdf2_many_rounds (compiled) hold
  `sha256`'s known answers, and `compute_fingerprint_pem`'s, against Python's.
- `tls_system_verifier` (Windows): the chain policy's statuses as errors; a server's chain whose
  check waits on a fetch from 127.0.0.1:47321, which never answers, ended by a deadline at once;
  a client's chain that would need the same fetch, refused at once.
- tests/manual/tls_system.ctx: Testing 6, by hand with `CTX_TEST_NETWORK=1`: `Trust::system` against
  1.1.1.1 (one.one.one.one) and 8.8.8.8 (dns.google), by name and by address, a HEAD each, and a
  name 8.8.8.8's certificate isn't for, `wrong_host`. Run on Windows and on Linux (2026-12-14),
  with every line as expected.

Built for UDP, name lookup and interfaces, in tests/cases/Net; `tcp_every_layer` has each layer's:

- `udp_loopback`: Testing 1's UDP, what a send and a bind fail with, a datagram to a closed port, and a
  `receive_from` cancelled and past its deadline.
- `udp_multicast`: what goes to a group through each interface leaves from that one, as Python sees it.
- `udp_through` and `tcp_sources`: through loopback, and through every other interface that is up, which
  mustn't reach a socket on loopback.
- `interfaces`: the loopback interface, names and indexes that differ, the one allocation.
- `lookup`: an address's text, `localhost`, `name.invalid`, what is no name, Testing 3's lookup, and
  `connect_host`.
- tests/manual/lookup_system.ctx: Testing 6's lookups, by hand with `CTX_TEST_NETWORK=1`: a public name,
  a time server's answer over UDP, and 20 lookups of fresh names stopped 0 to 19 ms after they start.
  Run on Windows, where each was stopped, and on Linux, where each answered (2026-12-18).

## Order of work

Each package is one sitting for one agent, in this order, each committed (by the user) before the
next. "Verified" is what must pass before it is done; every package also runs the whole suite.

1. **`task::wait_all_for`.** A deadline on a group's wait, which http.md's graceful stop uses, and
   which doesn't depend on networking: as `wait_for` is to `wait`,

   ```
   // As wait_all without its result: true once the group has no task (wait_all then returns at
   // once), false when `nanoseconds` passed first. 0 looks without waiting. A waiter asked to
   // stop stops the group and waits to the end, then returns true, as wait_all does.
   fn wait_all_for { mut threads: Threads, mut group: Group, nanoseconds: u64 } -> bool
   ```

   A change to std/task.ctx: `await_group` with a deadline, as `await` has one. Files: std/task.ctx,
   spec §17's `task` row. Verified: a group whose tasks end before the deadline
   (true, and `wait_all` then gives their first error at once), one whose task sleeps past it (false,
   the group untouched, then `cancel_all`), 0 on a busy group, and a waiter cancelled while it waits
   (the group stopped, true).
2. **Link by use.** `#c_link{ lib, archive, framework, dirs }` on capabilities: spec §18 and §17, ctxc's checker (a
   compiler attribute, as `#c_symbol` is), lowering collecting the libraries of reached extern fns, the
   driver passing them (and finding archives in `CTX_LIB_PATH`, with `-print-file-name`, and in `dirs`),
   and `ctxc build`'s C naming them for the suite's runner. Files: ctxc/check.ctx,
   ctxc/lower.ctx, ctxc/ir.ctx, ir_print/ir_read, ctxc/drive.ctx, spec.md. Verified: a test program whose
   capability names a library that doesn't exist builds when it doesn't call the extern fn and fails
   to link, naming it, when it does; `archive = true` with a missing archive fails naming it.
3. **Addresses.** std/net.ctx's `Ip`, `Address`, `parse_ip`, `parse_address`, `from_literal`, the
   writers, `is_loopback`, `eq_ip`, `bad_address`. Files: std/net.ctx, spec §17. Verified: tests of
   parsing and printing (RFC 5952's cases, scopes, bad text with its offset), a literal that is a
   compile error, run compiled and in the interpreter.
4. **TCP on Linux and macOS.** `Net`, `os::Net` in each layer (empty on POSIX; the interpreter's
   stopping the run), `net::Error` and the mapping, `connect`, `listen`, `accept`, `receive`, `send`,
   `shutdown`, `close`, addresses, `set_no_delay`, `set_keep_alive`, with non-blocking sockets and
   `ready`. Files: std/net.ctx, std/os/posix/os.ctx, std/os/linux/sys.ctx, std/os/macos/sys.ctx,
   std/os/interp/os.ctx. Verified: Testing 1, 2 and 3's TCP cases on Linux and macOS.
5. **TCP on Windows.** WSAStartup's once-guard, ConnectEx and AcceptEx, overlapped operations with
   `net_finish`, `SO_EXCLUSIVEADDRUSE`, `WSA_FLAG_NO_HANDLE_INHERIT`. Files: std/os/windows/os.ctx.
   Verified: Testing 1, 2, 3's TCP cases on Windows.

   std is compiled into every program, so std/net.ctx's calls need every layer's `os::tcp_*`: 4 and 5
   are built one after the other on one branch, each verified on its platforms, and committed together.
6. **Name lookup.** `lookup` and `connect_host`: getaddrinfo, GetAddrInfoExW with its cancel. Files:
   the layers, std/net.ctx. Verified: `localhost` gives a loopback address; an address's text gives
   itself without a lookup; `name.invalid` gives `not_found`; the cancel test on Windows.
7. **UDP.** The datagram functions, `SIO_UDP_CONNRESET`. Files: the layers, std/net.ctx. Verified:
   Testing 1's UDP cases and a cancelled `receive_from`.
8. **Server test and docs.** Testing 4; TCP's server example made to compile against the real
   API; spec §17's table rows for `net`. Files: tests, net.md, spec.md.
9. **The OpenSSL binding.** std/tls/openssl.ctx over memory BIOs; `os::Tls` in every layer with its
   `#c_link`s (Windows' static archives and their dependencies, Linux's `-l:libssl.so.3`, macOS's
   archives with Homebrew's `dirs` and the frameworks, the interpreter's empty, with `os::TLS` false);
   `tls::engine`, configs, identities, Linux's verification. Files: std/tls/openssl.ctx, std/tls.ctx,
   the layers. Verified on Linux: a handshake with a Python server using the test CA, and each
   certificate error.
10. **TLS streams.** `begin_client`, `begin_server`, `read`, `write`, `close`, `free`, the lock that
    lets one reader and one writer in, and the error mapping. Files: std/tls.ctx. Verified: Testing 5
    on Linux.
11. **Windows and macOS.** The static links checked on each, and the verify callback over
    `CertGetCertificateChain` and over `SecTrustEvaluateWithError`, as `os::tls_verify` in each layer
    (Linux's says "OpenSSL's own"). Files: the layers, std/tls/openssl.ctx. Verified: Testing 5 on
    each, and Testing 6's manual test once on each.

    As for 4 and 5, std/tls/openssl.ctx calls every layer's `os::tls_verify`, so 9 to 11 are one
    branch, committed together.

    Built (TLS, Built): 9 and 10 verified on Linux (WSL's Ubuntu 24.04, OpenSSL 3.0.13), 11 on
    Windows (MSYS2's OpenSSL 3.5), each with Testing 5 and Testing 6's manual test. macOS's is
    compiled only: there was no Mac.

## Decisions

1. **`Net` is one capability for TCP, UDP, lookup and TLS.** Considered and rejected: `Tls` of its
   own (it reaches nothing but sockets and the trust store, so it would be a permission no program
   holds without `Net`); `Dns` of its own (a program that connects to names needs both, always).
2. **Blocking calls, cancellation for deadlines**, as tasks decide for all IO (internals.md, Tasks,
   Decisions, 9 and 12): a deadline is the caller's (`task::run_within`), on every call a cancel
   stops. Rejected: timeouts per call and deadlines per socket (Timeouts).
3. **Sockets are numbers, as `proc::Pipe` and `fs::File` are**, closed by the program. Rejected: a
   socket that closes itself when its scope ends, which ctxlang has no destructors for; a handle type
   like `#loan_holder`, which would forbid storing sockets in a server's connection records.
4. **Listeners are IPv6-only, `SO_REUSEADDR` on POSIX and `SO_EXCLUSIVEADDRUSE` on Windows, TCP_NODELAY
   on**, with no options for the first two: each is the setting a server wants, and the systems'
   defaults differ in ways that surprise.
5. **UDP is in; multicast, Unix-domain and raw sockets are out** (UDP, Out of scope).
6. **Name lookup is the system's**, interruptible on Windows and checked before on POSIX. Rejected: a
   resolver of ctxlang's own (Name lookup).
7. **TLS is an engine over buffers that net drives**, so TLS adds no blocking and no cancellation of its
   own and works on every backend unchanged. Rejected: letting the library own the socket (OpenSSL's
   socket BIOs, Network.framework), which would put blocking calls outside `net`, out of reach of
   the cancel object and the event loop.
8. **Verification is the operating system's on Windows and macOS** whatever the engine, since only it
   knows the roots Windows installs on demand and the policies macOS's keychain holds. Rejected:
   reading the store into the engine (OpenSSL's winstore, Zig's and Python's way), which misses roots.
9. **Configs are explicit**, made once and shared. Rejected: a hidden cache of the system trust in a
   static, which would be state std keeps for the program without a place the program chose.

10. **OpenSSL 3 is the engine on every platform** (TLS, OpenSSL). Considered and rejected:
    - **Each operating system's TLS behind one API**: Schannel through SSPI on Windows, OpenSSL on
      Linux, and on macOS one of two Apple APIs, neither of which fits. Secure Transport takes IO
      callbacks, so it could run over buffers, but it is deprecated (since macOS 10.15), has no TLS
      1.3, and curl removed its Secure Transport backend in 2025. Network.framework has TLS 1.3 but
      owns the connection (`nw_connection`): it makes the socket, connects, and delivers on Apple's
      dispatch queues, so it can't run over a `net::Socket`; Apple has no TLS API over a socket a
      program owns. So macOS would need a bundled library anyway, which is OpenSSL. Beside that, three
      engines are three behaviours (cipher suites, errors, what each accepts) to test behind one API,
      and Schannel's SSPI loop is intricate (`SECBUFFER_EXTRA`, renegotiation,
      `SEC_I_CONTEXT_EXPIRED`), with a server's PEM key to import into CNG.
    - **TLS written in ctxlang**: TLS 1.2 and 1.3; X25519 and P-256; AES-GCM and ChaCha20-Poly1305;
      SHA-256 and SHA-384, HMAC, HKDF; RSA and ECDSA verification and a server's signing; DER, X.509,
      name matching and path validation; PEM. By Zig's std and Go's crypto/tls and crypto/x509, 20 to
      30 thousand lines, mostly crypto and X.509, whose bugs are security bugs. Constant-time code must
      survive a C compiler's optimizations, and fast, cache-safe AES-GCM needs AES-NI and PCLMULQDQ or
      ARMv8's crypto instructions, for which ctxlang has no intrinsics. Its trust would still be the
      operating systems' verifiers. As a fact about the design, not a plan: such an engine would sit
      behind the same `tls::engine` interface, and no caller of `tls` would change.
    - **Another library**: BoringSSL has no stable API and no releases; LibreSSL isn't in MSYS2;
      mbedTLS isn't either, and has no trust store; GnuTLS is in MSYS2 but LGPL, which a static link
      would put on every program, and isn't on macOS.
11. **Static OpenSSL on Windows and macOS, the system's on Linux.** An executable for Windows or macOS
    needs nothing beside it, and Linux's distributions update their OpenSSL for every program at once.
    The driver finds macOS's archives in `CTX_LIB_PATH` or Homebrew's two standard prefixes, which the
    layer's `#c_link` names, so `brew install openssl@3` is enough. It doesn't build OpenSSL: MSYS2 and
    Homebrew ship the archives, and OpenSSL's build needs Perl and its own configure step.

## Open questions

None: what this design left open is settled above (Decisions, 10 and 11; TCP, Happy Eyeballs).
