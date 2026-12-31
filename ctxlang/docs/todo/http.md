# HTTP: design

Status: **built** (Order of work, 1 to 8), threads.md's item 1, after net.md: `url` as std/url.ctx;
the core, connections, the client, `fetch` and the server as std/http.ctx; and base64, sha1 and
WebSocket as std/base64.ctx, std/sha1.ctx and std/websocket/ (a module), with std/random.ctx for the
client's keys. HTTP/1.1, client and server, written in ctxlang over `net` and `tls` (net.md), with URLs (`url`) and WebSocket
(`websocket`) beside it.

## Why

Fetching and serving over HTTP is most of what a program does with a network. It is a protocol over a
byte stream, not a system interface, so it is ctxlang code over `net::Socket` and `tls::Stream`, and
runs the same on every platform and backend. What it needs from the language is what std already
gives: buffers the caller passes, blocking calls a task can cancel, and tasks for deadlines and for a
server's connections.

## What other languages learned

- **Go's net/http** runs a goroutine per connection behind a `Handler` interface, and its client keeps
  a pool of connections per host in a shared `Transport`, follows up to 10 redirects, and reads proxy
  settings from the environment. Each of these is state or policy the library holds for the program;
  the pool's idle connections and the hidden timeouts are its most reported surprises.
- **Python's h11** is "sans-IO": the protocol is a state machine fed bytes and asked for bytes, with
  no socket in it. Its parsing is then testable at every byte boundary without a network, and any IO
  layer can drive it.
- **Zig's std.http** parses a message head in place, in a buffer the caller gives, and hands out
  slices of it; the buffer's size is the head's limit.
- **Request smuggling** (a front end and a back end disagreeing on where a body ends) taught every
  server to refuse a message with both `Content-Length` and `Transfer-Encoding`, or with two different
  lengths, and to refuse obsolete line folding; RFC 9112 codifies it.
- **HTTP/2 and HTTP/3** are what browsers use, but every server that speaks them speaks HTTP/1.1 too,
  chosen by ALPN or advertised over it (`Alt-Svc`).

So: a sans-IO core over caller buffers, a thin layer that drives it over `net` or `tls`, no hidden
pools or timeouts, and tasks for what is concurrent.

## Shape

```
fn main { mut io: Io, mut net: Net, mut mem: Mem, args: Args } -> i32 {
    let pages = mem::reserve{ &mem, size = 67108864 } ifnull { return 1 }
    let mut heap = arena::new{ buf = pages }
    let got = http::fetch{ &net, &heap, realloc = arena::alloc, url = args[0], options = http::FetchOptions{ .. } } iferr err{ error } {
        _ = @fmt(&io, "fetch failed: {}\n", error)
        return 1
    }
    _ = @fmt(&io, "{} {} bytes\n", got.status, got.body.len)
    return 0
}
```

Four levels, each usable alone:

1. **The core** (sans-IO): parsing a message head in a buffer into slices, deciding how its body is
   framed, decoding and encoding chunked bodies, writing heads into a buffer. No capability; runs in the
   interpreter.
2. **Connections**: a `Connection` over a socket or a TLS stream, with a buffer the caller gives;
   `send_request`, `read_response`, `read_body` for a client, `read_request`, `send_response` for a
   server. Blocking, cancellable through `net`.
3. **A client from a URL**: `connect` looks the host up, connects, and begins TLS if the scheme asks
   for it; the program then uses the connection as in 2, so it can stream a body of any length each
   way. `close` ends it.
4. **Helpers**: `fetch` (a whole request with redirects, the body into an allocator), over 3, and
   `serve_connection` (one connection's requests, each answered by the program's function).

## The core

```
namespace http {
    // A header field: a name and a value, slices of the buffer the head was read into or of the
    // caller's own bytes. Values are bytes, not utf8::String: HTTP's field values are octets
    // (RFC 9110 §5.5), which needn't be UTF-8.
    struct Header { name: []u8, value: []u8 }

    // The first field named `name`, compared without ASCII case; null if there is none.
    fn find_header { headers: []Header, name: []u8 } -> ?[]u8

    // The index of the next field named `name` at or after `from`: for fields that repeat.
    fn find_header_from { headers: []Header, name: []u8, from: usize } -> ?usize

    // Whether a comma-separated field value holds `token`, without ASCII case:
    // has_token{ value = "keep-alive, Upgrade", token = "upgrade" } is true.
    fn has_token { value: []u8, token: []u8 } -> bool

    // How a message's body ends (RFC 9112 §6.3).
    union Framing {
        none,                       // no body: HEAD's response, 1xx, 204, 304, a request without either field
        length{ n: u64 },           // Content-Length
        chunked,                    // Transfer-Encoding: chunked
        until_close,                // a response that ends when the server closes
    }

    // How a body this end sends is framed: what send_request and send_response write.
    union Body {
        none,
        bytes{ bytes: []u8 },       // all of it, with its Content-Length, in the same write as the head when it fits the buffer
        length{ n: u64 },           // n bytes, which write_body then sends
        chunked,                    // write_body sends chunks, finish_body the last
    }
}
```

**Lookup is case-insensitive and allocates nothing**: headers are a slice of `Header`s, the caller's
array, whose names and values point into the connection's buffer; `find_header` walks it. A program
with many lookups per message builds its own index; HTTP messages have tens of fields, which a walk
handles faster than a hash.

**What the parser refuses** (RFC 9112), with `malformed{ at }`, the offset in the head: a request line
or status line that isn't `METHOD SP target SP HTTP/1.x` or `HTTP/1.x SP 3DIGIT SP reason`; a field
name with anything but a token's characters, or whitespace before its colon; obsolete line folding (a
line starting with space or tab); bare CR; a message with both `Content-Length` and
`Transfer-Encoding`; two `Content-Length`s that differ, or one that isn't digits or overflows a `u64`;
a `Transfer-Encoding` whose last coding isn't `chunked` (`unsupported_coding` if it names a coding
besides `chunked`: http doesn't decode gzip or deflate). A version other than 1.0 and 1.1 is
`unsupported_version`. Lines end in CRLF; a bare LF is accepted as one, as RFC 9112 §2.2 allows.

**Chunked**, both ways: the decoder takes chunk sizes of at most 16 hex digits, ignores chunk
extensions, and reads trailer fields and drops them (RFC 9110 §6.5.1 lets a recipient discard them,
and nothing here uses them: trailers carry what HTTP/2's gRPC needs, which is out of scope). The
encoder writes a chunk per `write_body`, and `finish_body` writes `0\r\n\r\n`.

The core's functions are a parser over a buffer (`parse_request_head`, `parse_response_head`,
returning how much of the buffer the head took, or null while it is incomplete), `frame_request` and
`frame_response` (the Framing, from the head and, for a response, the request's method and the
status), a chunk decoder that is a struct fed bytes and giving body bytes (`Chunked`, `decode`), and
writers of heads into a buffer. Connections use them; a program over another transport may too.

Built (Order of work, 2 and 3) as std/http.ctx, whose header says it in full:

```text
namespace http {
    struct RequestHead { method: []u8, target: []u8, version: u8, headers: []Header, size: usize, content_length: ?u64, chunked: bool }
    struct ResponseHead { version: u8, status: u16, reason: []u8, headers: []Header, size: usize, content_length: ?u64, chunked: bool }

    fn parse_request_head { buffer: []u8, mut headers: []mut Header } -> !?RequestHead
    fn parse_response_head { buffer: []u8, mut headers: []mut Header } -> !?ResponseHead
    fn frame_request { head: RequestHead } -> Framing
    fn frame_response { head: ResponseHead, method: []u8 } -> Framing

    struct Chunked { state: ChunkState, left: u64, ... }         // Chunked{ .. } or a zero value starts one
    struct Decoded { used: usize, body: []u8, done: bool }
    fn decode { mut chunked: Chunked, input: []u8 } -> !Decoded

    fn write_chunk_head { into: []mut u8, size: u64 } -> usize
    const CHUNK_HEAD_MOST: usize = 18
    const CHUNK_END: []u8 = "\r\n"
    const LAST_CHUNK: []u8 = "0\r\n\r\n"

    fn write_request_head { into: []mut u8, method: []u8, target: []u8, host: []u8, headers: []Header, framing: Framing, close: bool } -> !usize
    fn write_response_head { into: []mut u8, status: u16, headers: []Header, framing: Framing, close: bool } -> !usize
}
```

It differs from the design above in these places, with what building it settled:

- **The parsers take `mut headers: []mut Header`**, a slice local of the caller's (`let mut
  headers = fields[..]`, then `&headers`). The fields they store hold slices of `buffer`, so they are
  good as long as it is. `read_response`, `read_request` and `serve_connection` take `mut headers` too.
- **A head is a struct** with `size`, the bytes the head took (what "how much of the buffer the
  head took" is), so the body or the next message begins at `buffer[size..]`; a parser's result
  is null while the head is incomplete.
- **The parsers check the framing fields, and framing can't fail.** A smuggling refusal needs the
  field's offset, which only the parser has, so the parsers refuse as they read and record
  `content_length` and `chunked`; `frame_request` and `frame_response` give a `Framing`, not a
  `!Framing`. `frame_response` also gives `none` for a 2xx to CONNECT (RFC 9112 §6.3), after
  which the connection is a tunnel: what a client through an HTTPS proxy needs.
- **Lines are read whole**: a parser looks at a line once its end has arrived, so a head is null
  until it is complete or a whole line in it is wrong, and the same bytes give the same answer
  however they arrived.
- **Too many fields and too large a head**: a field past the caller's array is
  `too_many_headers`. `head_too_large` isn't the parsers' to say: a head too large for its buffer
  is one still incomplete when the buffer is full, which only the caller sees, so a connection
  says it. A server answers both with 431 (RFC 6585).
- **The writers fail, not panic**, with `head_too_large` when `into` is too small: a head's size
  comes from fields and targets a program often takes from its input, so a short buffer is a
  run-time case, unlike url's sizes, which the caller computes before the call. They fail with
  `malformed{ at }` for bytes that can't be in a head (a CR in a value or a space in a target,
  which would inject a field) and for a field the writer writes itself (Host, Content-Length,
  Transfer-Encoding), at the offset it would have had. A status outside 100 to 599 and a request
  framed `until_close` panic: those are the program's own numbers and choices, not its input.
- **The writers take a `Framing`, not a `Body`**: a connection turns a `Body` into the framing its
  head declares (`bytes` is `length`), and `until_close` is how a server sends an HTTP/1.0 client a
  body it would have chunked; it writes `Connection: close`. `Body` is declared here for the
  connections.
- **The parsers refuse more than the design listed**: an HTTP/1.1 request without Host, and any
  request with two (RFC 9112 §3.2, a server's MUST); Transfer-Encoding in HTTP/1.0 (§6.1);
  `chunked` with parameters or twice; a status outside 100 to 599; a control byte in a value. A
  request may be preceded by empty lines, which are skipped (§2.2).
- **And read more**: a later HTTP/1.x as 1.1, as RFC 9110 §2.5 says a recipient should, where the
  design took only 1.0 and 1.1 (another major version is still `unsupported_version`); a status
  line without a reason; equal lengths, in two fields or a list ("5, 5"), as one (RFC 9110 §8.6).
  A request target is any bytes but spaces and controls: url reads its parts.
- **The chunk decoder gives slices**: `decode` consumes framing bytes and gives one run of body
  bytes as a slice of its input, so a connection copies body bytes once, and can receive a chunk's
  data (`left` bytes) straight into the program's buffer. Its `malformed{ at }` is the offset in
  the body, not 0, so a refusal says where it is. A size line longer than `CHUNK_LINE_MOST` (4096)
  bytes, or a trailer section longer than `TRAILERS_MOST` (16384), is malformed: both are dropped
  as they are read, so nothing else bounds what a peer sends there.

Tested in tests/cases/Http, compiled and interpreted: request and status lines and fields; each
refusal with its offset; the smuggling cases (both length fields, two lengths, a bad length,
obsolete folding, a coding before chunked, a coding after it, HTTP/1.0 with Transfer-Encoding);
bare LF; heads at every prefix, null until whole and refused at the same offset; framing for
HEAD, 1xx, 204, 304, CONNECT, HTTP/1.0 and until_close; the chunked decoder fed each body whole,
split at every byte boundary and a byte at a time, with its refusals; chunks written and decoded
back; heads written and parsed back, and refused into every shorter buffer; `find_header` and
`find_header_from` with case and repeats; `has_token`; and the panics of misuse.

## Connections

```
namespace http {
    // What a connection reads and writes: a socket, or a TLS stream over one. The connection
    // owns neither: the program closes them.
    union Stream {
        plain{ socket: net::Socket },
        secure{ tls: *mut tls::Stream },
    }

    // One HTTP/1.1 connection, a client's or a server's. `buffer` is the caller's: it holds a
    // message head, so its length is the longest head this connection takes, and what was
    // received past the head, which the body reads from first. 16 KiB is a good size.
    struct Connection {
        stream: Stream,
        buffer: []mut u8,
        start: usize,                   // received bytes not yet consumed: buffer[start..end]
        end: usize,
        reading: Framing,               // what is left of the body being read
        chunked: Chunked,               // its decoder's state, when it is chunked
        writing: Framing,               // what is left of the body being written
        method_head: bool,              // a client's last request was HEAD: its response has no body
        keep: bool,                     // whether the connection may carry another message after this one
    }

    fn open { stream: Stream, buffer: []mut u8 } -> Connection
}
```

Built with the server (Order of work, 6): `Stream`, `Connection`, `open`, `read_body`,
`discard_body`, `write_body` and `finish_body` as declared here and below, with keep-alive and
pipelining (the next head is read from what the buffer already holds). It differs in these places:

- **`Stream::secure`** joined once net.md's items 9 to 11 built `tls::Stream` (zultree's M9 step
  3), an arm in each match over a stream (`receive_from`, `send_to`, `finish_sending`): the
  program begins TLS on the socket and opens the connection over `secure{ tls = &stream }`, and
  ends the TLS stream itself. Finishing sending is `tls::finish` (close_notify). A peer that ends
  without close_notify is `tls::truncated`, an error, which `read_request` alone takes, between
  requests, for the peer finishing (RFC 9112 §9.8: no message is lost there); a body read until
  the close fails with it, as below. Tested in tests/cases/Net/tls_websocket. Building it found
  two things: a stream with a pointer has no `==`, so websocket compares a receiver's stream with
  its sender's arm by arm (the socket, or the TLS stream's address); and a websocket `Sender`
  that can hold a pointer makes every send's `&into sender` (from its `sync::Guarded`) a
  derivation of the whole local the sender is part of, so the task check refuses a task that
  shares `&socket.sender` while its starter receives on `&socket.receiver` of the same local. A
  program gives the receiver and the sender to a function of its own as two places instead
  (std/websocket's header says so); a check that knew a shared place's own address from the rest
  of its local would take the first shape again.
- **`Connection` has four more fields**: `kept`, the head being answered (below); `version`, the peer's last message's (a server sends a
  chunked body to an HTTP/1.0 client until the close); `responded`, whether the last request's
  response has begun, which was `Exchange.responded` (Serving, Built); and `continue_due`, a
  request's 100 Continue not yet sent. A client's `send_request` and `read_response` leave the
  last two alone.
- **A request's head stays at the buffer's start until the next is read**, since the `Incoming`'s
  slices point into it: received bytes move next to it, never over it. A head that fills the whole
  buffer is `head_too_large`, as it would leave no room for the rest. Building it found this: an
  early version moved received bytes to the buffer's start and wrote the response there, and a
  handler that read `exchange.request` after `send_response` read the response's bytes.
- **A server's response head is written into the part of the buffer that the request's head and
  received bytes don't hold**: the one buffer the design gives a connection also holds what a client
  pipelined, which a response mustn't overwrite. A head that doesn't fit there is `head_too_large`,
  so a buffer is the longest request head a server takes plus the response head it sends with it. A
  client's buffer is empty when it sends (the last body is read first, Keep-alive and reuse), so the
  whole buffer is its room.
- **`finish_body` on a `length` body not all written is `ended_early`**, not `malformed`, whose
  offset is into bytes the peer sent; the connection can't carry another message after it.
  `ended_early` also covers a peer that finished sending inside a head or a body.
- **`write_body` with no body being written panics** (after `Body::none` or `bytes`, which say no
  body follows), as misusing a task handle does. `finish_body` with none does nothing, so it may
  follow any response. A response to HEAD counts what `write_body` is given and sends none of it,
  and is finished whether the handler wrote its body or not.
- **`read_body` gives at most `into.len` bytes of a chunk** however much of it the buffer holds:
  the core gained `decode_most`, `decode` with a bound on the body bytes it gives, so no byte the
  decoder consumed is left over. A chunk's data with nothing buffered is received straight into
  `into`. An empty `into` reads 0.

### A client's

```
namespace http {
    struct Request {
        method: []u8 = "GET",
        target: []u8 = "/",             // what the request line names: a path and query, or, to a proxy, a whole URL
        host: []u8,                     // the Host field's value: a URL's authority
        headers: []Header = [],         // others; not Host, Content-Length, Transfer-Encoding or Connection, which http writes
        body: Body = Body::none,
        close: bool = false,            // ask the server to close after this exchange
    }

    struct Response {
        version: u8,                    // 10 or 11
        status: u16,
        reason: []u8,
        headers: []Header,              // a slice of the caller's array, pointing into the connection's buffer
        framing: Framing,
        keep_alive: bool,               // whether the connection may carry another request once this body is read
    }

    // Writes a request's head, and its body if it is `bytes`. A body that is `length` or
    // `chunked` follows with write_body and finish_body. net::closed, having sent nothing, if the
    // connection can't carry another request (Response.keep_alive was false, or it failed).
    fn send_request { mut net: Net, mut conn: Connection, request: Request } -> !

    // Writes some of a body: all of `bytes`, as a chunk if it is chunked. A `length` body fails
    // with body_too_large past its length.
    fn write_body { mut net: Net, mut conn: Connection, bytes: []u8 } -> !

    // Ends a body: the last chunk, or a check that a `length` body was all written (malformed
    // otherwise, and the connection can't be reused).
    fn finish_body { mut net: Net, mut conn: Connection } -> !

    // Reads a response's head into the connection's buffer and `headers`. 1xx responses but
    // 101 are read and passed over. no_response if the connection ended before a byte of one came.
    fn read_response { mut net: Net, mut conn: Connection, mut headers: []mut Header } -> !Response

    // Reads at most into.len bytes of the body: how many, 0 at its end. Chunked bodies come
    // de-chunked.
    fn read_body { mut net: Net, mut conn: Connection, into: []mut u8 } -> !usize

    // The rest of the body in memory from an allocator; body_too_large past `limit` bytes.
    fn read_whole_body(S) { mut net: Net, mut conn: Connection, mut heap: S, realloc: alloc::Fn(S), limit: usize } -> !alloc::Bytes

    // Reads the rest of the body and drops it, so the connection can carry the next request.
    fn discard_body { mut net: Net, mut conn: Connection } -> !
}
```

**Keep-alive and reuse.** A connection carries requests one after another: once a response's body has
been read to its end and `keep_alive` is true, `send_request` may send the next on it. `keep_alive` is
HTTP/1.1's default unless either end said `Connection: close`, and HTTP/1.0's only with
`Connection: keep-alive`; an `until_close` body ends it. Sending a request while the last response's
body is unread is the program's error, and panics, as a task handle's misuse does: reading or
discarding it is a decision about the server's bandwidth that http won't make silently.

**A connection the server closed while it was idle** shows only when the next request is made on it,
and a program that reuses connections must tell that from a response cut short: after the first it may
send the request again on a new connection, after the second the server has surely acted on it.
`read_response` fails with `no_response` when the connection ended before one byte of a response came,
by the peer finishing, by a reset, or over TLS without close_notify, and with `ended_early` (or the
stream's error) once any byte has. After `no_response` on a reused connection, a program may repeat a
request whose method is idempotent (RFC 9110 §9.2.2); whether to is its choice, since a server may
have run the request and died before it answered. http never repeats one itself.

**A connection that holds bytes nobody asked for** can't carry a request: what a server sent between a
response's end and the next request (a 408 as it closes an idle connection) would be read as that
request's response. `send_request` finds the buffer not empty and fails with `net::closed`.

**A server that answers before it has the whole body**, with a 413 or a 401, may close at once, and the
send then fails with `net::reset` or `net::closed` while the response waits to be read. So a failed
send doesn't end the exchange: after `send_request`, `write_body` or `finish_body` fails with the
stream's error, `read_response` may be called, and gives the response if it arrived or `no_response`
if it didn't. A response may also be read before the body is finished, with nothing failed. Either
way a request's body that wasn't all sent makes `keep_alive` false. It is a best effort, as in every
client: a reset can destroy a response the system had received but the program hadn't read, which is
why a server should linger (Serving, Built). A server that answers, neither reads nor closes, and so
blocks the send, is stopped by the caller's deadline.

**A request without a body** says `Content-Length: 0` when its method is POST, PUT or PATCH, for which
a server expects one (RFC 9110 §8.6), and nothing about a body otherwise.

**After 101**, or a 2xx to CONNECT, HTTP is over on the connection: `take_over` gives the stream and the
bytes that arrived past the head, as it does a server's handler.

**No pool.** http keeps no connections between calls. A pool is state shared by tasks (a lock, memory,
connections keyed by host and TLS config, idle limits, and what to do with a connection the server
closed while it sat idle), which is policy a program sets for itself; a program keeps its connections
in its own structures, per task or behind its mutex. What keep-alive gives most of, reusing one
connection for a sequence of requests, is the API above.

**No pipelining** by the client: one request at a time, since a server may close after any response
and the requests after it would be lost with no way to tell which ran. A server reads pipelined
requests in order (the next head is already in the buffer).

**`Expect: 100-continue`** isn't sent by the client: it trades a round trip for not sending a body the
server will refuse, and a server must read or close in either case. A server answers it (below).

**Proxies** are the program's: the proxy's address, from the environment or the system's settings,
which differ per platform, isn't http's to read. Through an HTTP proxy, a program connects to it and
sends `target` as the whole URL; for HTTPS, it sends `CONNECT host:443` with `send_request`, reads the
response, and begins TLS on the same socket with `tls::begin_client`. Both are the API above.

**Cookies and authentication** are headers the program writes and reads. A cookie jar is a policy
store (domains, paths, the public suffix list), the program's to keep. Basic authentication is a
header with base64 (`base64`, WebSocket's package); Digest and other schemes are out of scope, since
servers that use them use them with TLS-terminated proxies and they are a header each way over this
API.

Built (Order of work, 4) as declared, with what building it settled:

- **`Connection` has three more fields**: `asked`, whether the last request was HEAD, CONNECT or
  another, which its response's framing needs (`method_head` is a server's alone: it stops a body
  being written, and a client's HEAD may have one); `awaiting`, a request sent whose response isn't
  read; and `failed`, a send or a receive that failed, after which `close` sends nothing.
- **The order of `send_request`'s refusals**: an unread body panics; a connection that can't carry a
  request is `net::closed`; an unread response, or an unfinished body, panics.
- **`net::aborted` counts as the peer ending the connection**, beside `net::reset`, `net::closed` and
  `tls::truncated`: Windows says it of a connection it gave up on.
- **`read_whole_body` allocates as bytes arrive**, doubling, whatever length the peer claimed, but for
  a claim of at most 1 MiB, which it takes at once. A claim past `limit` fails before anything is read.

### From a URL

```
namespace http {
    // A client's connection with what is under it: the socket and, for https, the TLS stream. The
    // caller's, zero until `connect` fills it. Requests go on `client.conn`. It isn't copied or
    // moved while it is connected: `conn` points to `session`.
    struct Client {
        conn: Connection,
        socket: net::Socket,
        session: tls::Stream,
        connected: bool,
        secure: bool,
    }

    // At least this many bytes for connect's buffer: TLS's records, and 16 KiB for heads.
    const CLIENT_BUFFER: usize = tls::BUFFER + 16384

    // Looks up `to`'s host, connects to its port or its scheme's, and for https (and wss) begins
    // TLS, checked for that host against `config`, or against the system's roots if it is null.
    // Failed, nothing is left open. unsupported_scheme but for http, https, ws and wss.
    fn connect { mut net: Net, mut client: Client, to: url::Url, config: ?tls::ClientConfig, buffer: []mut u8 } -> !

    // Ends TLS and closes the socket, whatever state the connection is in. Nothing if it isn't
    // connected, so it may stand in a defer.
    fn close { mut net: Net, mut client: Client }

    // A GET of `to`: its target and its authority as Host, for the program to change.
    fn make_request { to: url::Url } -> Request
}
```

A download of any size, or a stream of events that never ends, in a fixed amount of memory:

```
fn download { mut net: Net, to: url::Url, sink: &fn{ bytes: []u8 } -> ! } -> !u16 {
    let mut buffer: [http::CLIENT_BUFFER]u8
    let mut client: http::Client
    try http::connect{ &net, &client, to, config = null, buffer = buffer[..] }
    defer http::close{ &net, &client }
    try http::send_request{ &net, conn = &client.conn, request = http::make_request{ to } }
    let mut fields: [100]http::Header
    let mut headers = fields[..]
    let response = try http::read_response{ &net, conn = &client.conn, &headers }
    let mut chunk: [65536]u8
    while true {
        let n = try http::read_body{ &net, conn = &client.conn, into = chunk[..] }
        if n == 0 { break }
        try sink{ bytes = chunk[..n] }
    }
    return response.status
}
```

- **The place is the caller's**, as `tls::Stream` is, because `conn` points to `session`: a `Client`
  returned by value would leave that pointer behind.
- **It follows no redirects**: the program sees the 3xx, and `fetch` is for one that doesn't want to.
- **ALPN**: a config that offers other protocols may have the server choose one, `h2` say, which this
  isn't. Anything chosen but `http/1.1` fails with `tls::incompatible`.
- **`close` sends close_notify** if the connection failed nowhere, and doesn't wait for the peer's.
- **User information** in the URL isn't sent: RFC 9110 §4.2.4 deprecates it, and a program that wants
  Basic authentication writes the field.
- **Host** is written without an IPv6 zone, which means something only on this machine (RFC 6874 §1),
  and a **target** that is only a query with "/" before it: the writers of a request's head do both,
  so `Url`'s slices can be passed as they are.
- **ws and wss** connect too, so a WebSocket client gives `client.conn.stream` to `websocket::connect`.

Built (Order of work, 5) as declared. The buffer's first `tls::BUFFER` bytes are TLS's and unused over
http, so the longest head is the same over both.

### A server's

```
namespace http {
    struct Incoming {
        method: []u8,
        target: []u8,
        version: u8,
        headers: []Header,
        framing: Framing,
        keep_alive: bool,
        expects_continue: bool,         // Expect: 100-continue: send_continue before reading the body
    }

    // Reads a request's head. Null when the peer closed the connection before a new request
    // began, which is how a kept-alive connection ends.
    fn read_request { mut net: Net, mut conn: Connection, mut headers: []mut Header } -> !?Incoming

    // Writes "100 Continue", for a request that expects it, before its body is read.
    fn send_continue { mut net: Net, mut conn: Connection } -> !

    // Writes a response's head, and its body if it is `bytes`. `close` asks to end the
    // connection after it; so does a request that asked to, and a body that is none of
    // `bytes`, `length` or `chunked` for HTTP/1.0.
    fn send_response { mut net: Net, mut conn: Connection, status: u16, headers: []Header, body: Body, close: bool } -> !
}
```

A request's body is read with `read_body`, `read_whole_body` and `discard_body`, as a response's is,
and a response's sent with `write_body` and `finish_body`. A handler that doesn't read the whole body
leaves the rest for `serve_connection`, which discards up to 64 KiB of it and otherwise closes the
connection rather than read a body nobody wants.

## URLs

```
namespace url {
    // A URL's parts, slices of the text it was parsed from (RFC 3986). `port` is null when the
    // URL has none; `host` has no brackets ("::1") and no zone, which is `zone`; `authority` is
    // what a Host field takes ("[::1]:8080"), without user information; `target` is the path and
    // query, as a request line takes them, "/" when both are empty. `user`, `authority`, `query`
    // and `fragment` are null without their `@`, `//`, `?` or `#`, and "" with nothing after it.
    struct Url {
        scheme: []u8,
        user: ?[]u8,
        host: []u8,
        zone: []u8,
        port: ?u16,
        authority: ?[]u8,
        path: []u8,
        query: ?[]u8,
        fragment: ?[]u8,
        target: []u8,
    }

    error bad_url{ at: usize }

    fn parse { text: []u8 } -> !Url

    // The URL `reference` names relative to `base` (RFC 3986 §5.2, with dot segments removed),
    // written into `into`, and parsed: what a redirect's Location gives.
    fn resolve { base: Url, reference: []u8, into: []mut u8 } -> !Url

    // Whether a scheme is `name`, a lower-case one, without case.
    fn is_scheme { scheme: []u8, name: []u8 } -> bool

    // The port a scheme implies: 80 for http, 443 for https, 80 and 443 for ws and wss.
    fn default_port { scheme: []u8 } -> ?u16

    // %XX escapes decoded into `into`: how many bytes. bad_url for a broken escape.
    fn decode_percent { text: []u8, into: []mut u8 } -> !usize

    // Bytes other than RFC 3986's unreserved ones escaped into `into`: for a query's values.
    fn encode_percent { text: []u8, into: []mut u8 } -> usize

    // An @fmt writer: the URL as text.
    #write
    fn push_url(S) { mut b: utf8::Builder(S), u: Url } -> !

    // A request line's target, "/" before an empty path: a writer to bind (push_target{ u, _ }).
    fn push_target(S) { mut b: utf8::Builder(S), u: Url } -> !
}
```

A scheme is matched without case; a host isn't changed (no IDNA: net.md, Name lookup), and an IPv6
host's `%zone` is decoded. Query strings stay bytes: `application/x-www-form-urlencoded`'s `+` and
pairs are a program's to split, with `decode_percent`. `url` is pure.

Built (Order of work, 1) as declared above, which differs from the first design in four places, with
what building it settled, and std/url.ctx's header saying it in full:

- **Empty and absent differ**: `user`, `authority`, `query` and `fragment` are `?[]u8`. RFC 3986's
  resolution (§5.2.2) tells a query that is there and empty ("?") from none, and so does writing a
  URL back, which a slice that is "" for both can't.
- **The zone is a field of its own.** `host` is a slice of the text, and the decoded
  "fe80::1%eth0" isn't in the text "[fe80::1%25eth0]", so `host` is the address ("fe80::1") and
  `zone` what follows `%25` ("eth0"), both slices, with no storage in `Url`. A zone's own escapes
  stay, as in every part; a bare `%` (which RFC 6874 lets browsers accept) is `bad_url`, since
  "%25" would then read two ways. `authority` keeps the zone as written.
- **`target` with an empty path and a query.** "http://h?x" holds no "/?x" to slice, so `target`
  is "?x" there; `push_target` writes a request line's target in every case, which is what
  `fetch` sends.
- **`encode_percent` returns `usize`**, not `!usize`: its only failure would be a short `into`.

And:

- **A short `into` panics**, in `resolve`, `decode_percent` and `encode_percent`, as
  `utf8::encode` and `utf8::fmt_i64` do: how much is enough is known before the call (`text.len` to
  decode, `3 * text.len` to encode, the base's text plus the reference plus 2 to resolve), so a
  short buffer is the caller's mistake, not the text's.
- **A bracketed host is read by `net::parse_ip`**, so a URL's IPv6 address is exactly what net
  reads, and `bad_url`'s offset is net's moved to the whole text. A bracketed v4 address and
  IPvFuture ("[v1.x]", never defined) are `bad_url`.
- **Strict text**: every byte is one RFC 3986's grammar allows in its part, so a space or a byte
  past 127 is `bad_url` (a program with such text encodes it), a port is digits to 65535 with
  leading zeros allowed, and an empty port is none. `parse` reads relative references too, a
  request line's origin-form target among them.
- **A resolved path that would begin with "//"** without an authority ("a:/b" and "..//c") begins
  "/.//" instead, which reads back as a path; RFC 3986 §5.2.4 leaves it to be misread as an
  authority.
- **`is_scheme`** joined the API: `default_port` needs it, and so do `fetch`'s scheme checks.

Tested in tests/cases/Url, compiled and interpreted: RFC 3986 §5.4.1's and §5.4.2's examples, all
of them; every part with empty and absent ones; IPv6 hosts and zones; bad text with its offsets;
percent-encoding both ways; `default_port`; `push_url` and `push_target` round trips; a short
`into` for each of the three; and a const computed from `parse` while compiling.

## Fetch

```
namespace http {
    struct FetchOptions {
        method: []u8 = "GET",
        headers: []Header = [],
        body: []u8 = "",
        redirects: u32 = 10,            // redirects followed at most; 0 follows none and returns the 3xx
        limit: usize = 67108864,        // the body's most bytes: 64 MiB
        tls: ?tls::ClientConfig = null, // for https: null makes one that trusts the system's roots, for this call
    }

    // A response, all of it in memory from the allocator: its fields, its body, and `text`, the
    // copied bytes that `headers` and `url` are slices of. `url` is the one that answered, after
    // any redirects.
    struct Fetched { status: u16, headers: []mut Header, body: alloc::Bytes, url: []u8, text: alloc::Bytes }

    // Sends a request to `url` on a connection of its own, follows redirects, and reads the
    // final response whole. The connection is closed before it returns. Statuses aren't errors:
    // a 404 is a Fetched.
    fn fetch(S) { mut net: Net, mut heap: S, realloc: alloc::Fn(S), url: []u8, options: FetchOptions } -> !Fetched

    fn free_fetched(S) { mut heap: S, realloc: alloc::Fn(S), fetched: Fetched }
}
```

**Redirects are followed by `fetch`**, and never by the connection level, where the program sees every
response. `fetch` is for the program that wants a resource and doesn't care how many hops it took; the
rules are browsers' and RFC 9110 §15.4's:

1. 301 and 302 repeat a POST as GET without its body, and any other method as it was, body
   included. 303 repeats a HEAD as HEAD and every other method as GET without a body. 307 and 308
   repeat the method and body.
2. When the body is dropped, so are the fields that described it: those named `Content-*`, `Digest`
   and `Last-Modified` (RFC 9110 §15.4).
3. `Location` is resolved against the URL that gave it (`url::resolve`), and takes its fragment if it
   has none of its own (RFC 9110 §10.2.2). A 3xx without a `Location` is the response, as are 300,
   304 and any other status.
4. To another origin (scheme, host or port), `Authorization`, `Cookie` and `Proxy-Authorization` are
   dropped from `options.headers`, and stay dropped if a later redirect comes back.
5. From https to http fails with `insecure_redirect`: a redirect must not move a request off TLS
   without the program choosing to.
6. Past `options.redirects`, `too_many_redirects`.

**`fetch` is `connect`, `send_request`, `read_response`, `read_whole_body` and `close`**, once per hop,
with `Connection: close`. When a send fails because the server closed, it reads the response, if one
came, and otherwise fails with the send's error. It never repeats a request on its own.

`fetch`'s buffer (`CLIENT_BUFFER`, 52 KiB) is on its stack, so a task that fetches needs
about 60 KiB of stack for it, within a worker's 8 MiB and the Evented default's 256 KiB.

Built (Order of work, 5) as declared. A response's fields are at most 100 (`too_many_headers`) and its
head at most 16 KiB (`head_too_large`). Tested in tests/cases/Http/client_python_peers, with the
connections, and against public servers by hand in tests/manual/fetch_system.ctx.

**An https URL without `options.tls`** gets a config made for the call with `Trust::system`, and
freed before `fetch` returns, also when a redirect leads from http to https. Making one loads the
distribution's bundle on Linux, some milliseconds; on Windows and macOS the OS verifies each chain, so
a config costs little. A program that fetches often makes one config and passes it.

**Deadlines** are the caller's, as for every blocking call: `task::run_within` around `fetch`
(internals.md, Tasks, Deadlines, whose example is a fetch).

## Serving

```
namespace http {
    struct Limits {
        head_ns: u64 = 30000000000,     // for the next request's head to arrive whole, from when the connection is ready for it
        headers: usize = 100,           // fields per request; the caller's array is this long
        requests: u32 = 0,              // requests per connection before it closes; 0 for no limit
    }

    // What a handler gets: the request, and the connection to read its body from and send the
    // response on. It must send one response (serve_connection sends 500 if it didn't).
    struct Exchange { conn: *mut Connection, request: Incoming, responded: bool }

    // How a connection ended when nothing failed: each is an ordinary end.
    union Ending {
        peer_finished,                          // the peer finished sending between requests
        idle,                                   // no byte of a next request arrived within Limits.head_ns
        closed,                                 // a response ended it: Connection: close, an until_close body, 101, Limits.requests
        refused{ status: u16, why: error },     // a request it couldn't read, answered with `status`; `why` is what was wrong
    }

    // Answers one connection's requests, each with `handle`, until the connection ends, and
    // says how it ended. A request it can't parse gets 400 (431 for a head larger than the
    // buffer, 501 for an unknown transfer coding, 505 for the version), which ends the
    // connection, `refused`. Its errors are failures: a reset, a head that stalled (timed_out),
    // `handle`'s, a body cut short, a caller's deadline, a cancel. The head's deadline is put on
    // its read with task::run_within, on the caller's thread, as everything here runs.
    fn serve_connection { mut net: Net, mut conn: Connection, mut headers: []mut Header, limits: Limits, handle: &fn{ mut net: Net, mut exchange: Exchange } -> ! } -> !Ending

    // A whole response, for a handler: status, headers, and the body as bytes.
    fn respond { mut net: Net, mut exchange: Exchange, status: u16, headers: []Header, body: []u8 } -> !
}
```

**A head's deadline is the read's.** A server must not wait forever for a client that opened a
connection and sends nothing, or sends a head a byte a minute. Deadlines are cancellation at a time
(net.md, Timeouts), so `serve_connection` reads each head under one, `task::run_within`, on the
connection's own thread: the receive that is waiting when it passes stops, and the connection
ends. A connection holds one thread, its own, whether it is busy or idle between requests. A handler that reads a body slowly is the handler's to bound the
same way; `serve_connection` doesn't time a body, whose size and pace only the handler knows.

**How a connection ended is a value; only a failure is an error.** A kept-alive browser leaves
its connection idle between requests until the server's deadline closes it, every time: that,
the peer finishing between requests, and a response that ends the connection are how
connections end, and `serve_connection` returns them as an `Ending`. A deadline that passes
with part of a head received is a client that stalled, `timed_out`, an error with a reset, a
handler's error and a body cut short, so that a program that logs or counts its connections'
errors sees failures only. A request it refuses was answered, so it is an `Ending` too,
`refused`, with the status sent and the parser's error: the program's access log has a line for
it as for any response, from the value, which no handler saw.

**The accept loop is the program's**, a task per connection in a `task::Group`, as net.md's server
is (TCP, A server). `http` has no `serve` that accepts and starts tasks itself: what the handler is given would have to go
through it, as a `&thread fn` it calls from many tasks. The loop is twenty lines, and shows what runs concurrently
and what each connection costs.

### A small server

```
// A connection's task. How it ended, an http::Ending (the client left or went idle, a response
// closed it, a request was refused), is ordinary, and dropped; what fails it (a reset, a head
// that stalled, a handler's error) is its error, and fails it alone: the group keeps its
// failures.
fn connection { mut net: Net, socket: net::Socket, site: Site } -> ! {
    defer net::close{ &net, socket }
    let mut buffer: [16384]u8
    let mut fields: [100]http::Header
    let mut headers = fields[..]
    let mut conn = http::open{ stream = http::Stream::plain{ socket }, buffer = buffer[..] }
    _ = try http::serve_connection{ &net, &conn, &headers, limits = http::Limits{ .. }, handle = answer{ site, _ } }
}

fn answer { site: Site, mut net: Net, exchange: http::Exchange } -> ! {
    let r = exchange.request
    if not slice::eq_bytes{ a = r.method, b = "GET" } {
        return http::respond{ &net, exchange, status = 405, headers = [http::Header{ name = "Allow", value = "GET" }], body = "" }
    }
    let page = site_page{ site, path = r.target } ifnull {
        return http::respond{ &net, exchange, status = 404, headers = [], body = "not found\n" }
    }
    return http::respond{ &net, exchange, status = 200, headers = [http::Header{ name = "Content-Type", value = "text/html" }], body = page }
}

// Writes what the connections failed with to standard error, as far as the group holds them,
// without waiting for more: a deadline of 0 gives a failure held already, and fails rather
// than wait.
fn report_failures { mut io: Io, mut threads: Threads, mut connections: task::Group } {
    let mut err = io::to_stderr{ &io }
    while true {
        let failure = task::run_within{ cancel = &threads, nanoseconds = 0, run = task::wait_failure{ &threads, group = &connections, _ } } iferr { return } ifnull { return }
        _ = @fmt(&err, "a connection failed: {}\n", failure)
    }
}

// Accepts until cancelled. The group is this function's local: however it returns, every
// connection's task ends first. Only the group's holder reads its failures, so the loop does,
// after each accept, and once a second when no client connects.
fn serve { mut io: Io, mut net: Net, mut threads: Threads, listener: net::Listener, site: Site } -> ! {
    let mut connections = task::Group{ failures = task::Failures::keep, .. }
    while true {
        report_failures{ &io, &threads, &connections }
        let socket = task::run_within{ cancel = &threads, nanoseconds = 1000000000, run = net::accept{ &net, listener, _ } } iferr err{ error } {
            match error {
                task::deadline_passed => { continue }                 // no client for a second
                net::aborted => { continue }                          // a client gave up while queued
                net::too_many_open => {
                    thread::sleep{ &threads, nanoseconds = 100000000 }  // let connections end
                    continue
                }
                else => { return error }
            }
        }
        task::start_concurrent_in{ &threads, group = &connections, run = connection{ &net, socket, site, _ } } iferr {
            net::close{ &net, socket }                                // no thread for it: refuse it
        }
    }
}
```

**A connection fails alone.** The group keeps its tasks' failures (`task::Failures::keep`, spec
§17, `task`): a connection's error cancels no other connection, and waits in the group, in order,
until the group's holder reads it with `task::wait_failure`. Only the holder may touch the group,
so a reporter task of its own can't read it while `serve` accepts; `serve` reads them itself,
between accepts, with a deadline of 0, and puts a second's deadline on its accept so that a quiet
server still reports them. Past the 64 failures a group holds at once (its `kept` setting), the
rest are counted, `task::count_dropped`, not held.

Each connection's buffers are its task's locals, on the worker's stack: nothing is allocated per
connection, and nothing needs returning to a free list. Each connection has a copy of `site`, small
as it is; one that is large, or changes while it is served, is behind a `sync::Guarded` (spec §17, `sync`). This server, and
`serve_until` below, are compiled and run as tests/cases/Http/small_server.ctx, with `site_page` of
its own, which stops `serve_until` with `stop::ask`, as Ctrl-C would.

### Stopping

**Stopping at once** is cancelling the task that runs `serve`: `accept` fails with `cancelled`,
`serve` returns, and its group's scope cancels every connection, whose blocked reads fail and whose
`defer`s close their sockets.

**Stopping gracefully** lets requests in progress finish. A task waits to be asked to stop, and the
accept loop looks every tenth of a second whether it was; then the connections have a grace period, with
`task::wait_all_for`, a group's `wait_for` (net.md, Order of work, 1: a change to std/task.ctx):

```
// Notes that the program is asked to stop: Ctrl-C, or the system asking.
fn watch_stop { mut stop: Stop, asked: sync::Atomic(bool) } -> ! {
    _ = try stop::wait{ &stop }
    sync::store{ atomic = asked, value = true }
}

fn serve_until { mut io: Io, mut net: Net, mut threads: Threads, mut stop: Stop, listener: net::Listener, site: Site, grace_ns: u64 } -> ! {
    let asked = try sync::atomic(bool){ &threads, value = false }
    defer sync::free_atomic{ atomic = asked }
    let mut connections = task::Group{ failures = task::Failures::keep, .. }
    let mut watcher: task::Task(!)
    try task::start_concurrent{ &threads, task = &watcher, run = watch_stop{ &stop, asked, _ } }
    while not sync::load{ atomic = asked } {
        report_failures{ &io, &threads, &connections }
        let socket = task::run_within{ cancel = &threads, nanoseconds = 100000000, run = net::accept{ &net, listener, _ } } iferr err{ error } {
            if error is task::deadline_passed { continue }
            return error
        }
        task::start_concurrent_in{ &threads, group = &connections, run = connection{ &net, socket, site, _ } } iferr {
            net::close{ &net, socket }
        }
    }
    let ended = task::wait_all_for{ &threads, group = &connections, nanoseconds = grace_ns }
    report_failures{ &io, &threads, &connections }
    if not ended {
        task::cancel_all{ &threads, group = &connections }  // the grace period is over
    }
}
```

The connections' failures don't end `serve_until`: the group holds them, and `serve_until` reports
what is left after the grace period, before `cancel_all` drops what is unread. What the cancel ends fails with
`cancelled`, which is the stop's, not a connection's, and is dropped with it.

`stop::wait` (spec §17, `stop`) returns when the console or the system asks the program to stop:
Ctrl-C, Ctrl-Break or the console closing on Windows, SIGINT or SIGTERM on Linux and macOS, or the
program itself with `stop::ask`. A second request ends the program at once, so a person whose
graceful stop takes too long presses Ctrl-C again. On Windows the console closing (`terminate`)
leaves the program about 5 seconds, so a grace period that the Reason `wait` returns says is a
`terminate` must fit in them.

The connections' tasks finish their exchange and then wait for the next request's head, so a client
that keeps its connection idle holds it until the grace period ends, when the cancel reaches it. A
handler that should end kept-alive connections sooner sends `close = true` once the program says it is
stopping (a flag it reads with atomics).

### Built

Built (Order of work, 6) in std/http.ctx, whose header says it in full:

```text
namespace http {
    struct Incoming { method: []u8, target: []u8, version: u8, headers: []Header, framing: Framing, keep_alive: bool, expects_continue: bool }
    fn read_request { mut net: Net, mut conn: Connection, mut headers: []mut Header } -> !?Incoming
    fn send_continue { mut net: Net, mut conn: Connection } -> !
    fn send_response { mut net: Net, mut conn: Connection, status: u16, headers: []Header, body: Body, close: bool } -> !

    struct Limits { head_ns: u64 = 30000000000, requests: u32 = 0 }
    struct Exchange { conn: *mut Connection, request: Incoming }
    const DISCARD_MOST: u64 = 65536
    const LINGER_NS: u64 = 2000000000
    union Ending { peer_finished, idle, closed, refused{ status: u16, why: error } }
    fn serve_connection { mut net: Net, mut conn: Connection, mut headers: []mut Header, limits: Limits, handle: &fn{ mut net: Net, exchange: Exchange } -> ! } -> !Ending
    fn respond { mut net: Net, exchange: Exchange, status: u16, headers: []Header, body: []u8 } -> !
}
```

The design predates `&thread fn` (spec §5, rule 5; §15, Tasks), which replaced `#task` fns. Against it:

- **The handler is a plain `&fn`**, `handle: &fn{ mut net: Net, exchange: Exchange } -> !`. It
  runs in `serve_connection`, on the thread of the connection's task, which the program started
  with a bind it wrote, where `&thread fn` checked it (rule 1). `serve_connection` starts no task
  (the head's deadline is `run_within`'s, below). A `&thread fn` handler would refuse
  one that holds a thread-bound capability for no reason, and a program's handler binds what it
  wants (`answer{ site, _ }`, or `&threads` to sleep), as a `&fn` local may.
- **The head's deadline is `task::run_within`'s, on the connection's thread.** A helper,
  `read_request_within`, runs `read_request{ &net, &conn, &headers, _ }` under a deadline
  `head_ns` from now. A receive that is waiting when it passes stops and fails with
  `task::deadline_passed`, which the helper returns as `timed_out`; one that got bytes as it came
  gives them, and a head they complete is served. A head the buffer already holds whole, as a
  pipelined one is, is parsed without a wait. A deadline the program put around
  `serve_connection` that passed first is the program's: `task::check` after `run_within` tells
  it from the head's, and it is returned as `deadline_passed`, as a cancel is returned as
  `cancelled`. This was a task of its own per head (`start_concurrent`, `wait_for`, `cancel` at the
  deadline), until serve measured what it cost: a second thread for every connection waiting for
  a head, and 25 to 50 µs per request (serve/PLAN.md, Findings 2). With `run_within`,
  `serve_connection` takes no `Threads`.
- **`Exchange` is `{ conn, request }`, and handlers take it read-only.** `responded` moved to the
  connection: a handler that answers with `send_response{ conn = exchange.conn, ... }`, to stream
  a body, never touches the Exchange, so only the connection can know whether a response began.
  `respond` takes `exchange` read-only too (`respond{ &net, exchange, ... }`).
- **`Limits` has no `headers`**: the caller's array is the field limit, as everywhere (Decision 2),
  and a second number could only disagree with it.
- **The examples changed to compile and run**: `answer` and `respond` take the exchange
  read-only. `connection` dropped `serve_connection`'s error (`iferr {}`) until a group could
  keep its tasks' failures: a group's task that failed cancelled its others, so a client's reset
  or a head that didn't arrive in time would have ended every connection of the server. The
  groups are `Failures::keep` groups now (910508b2), `connection` returns its error, and the
  accept loops report what the connections failed with.

And what building it settled:

- **A head's deadline ends the connection silently**, and the program's `defer` closes the
  stream. No 408 is sent: on an idle kept-alive connection a client may send a request as the
  deadline comes, and would read a 408 as that request's answer.
- **`serve_connection` returns an `Ending`** (Decision 19), `peer_finished`, `idle`, `closed` or
  `refused{ status, why }`, and fails only for a failure. It returned `!` at first, the
  ordinary ends as success with nothing in it and both the head's deadline and a refusal as
  errors: serve logged every idle browser connection as `a connection failed: http::timed_out`,
  and mapped http's errors back to the statuses `refuse` chose to log its refusals
  (friction.md's entry 42, fixed by this change), which would have logged twice a handler's own
  error of the same kind. A head's deadline is `idle` when the buffer holds nothing of a next
  request, no bytes or only the empty lines a request may follow (RFC 9112 §2.2), as
  `read_request` already judged a peer that finished sending, and `timed_out` otherwise. A reset
  is an error wherever it comes: it is the stream's, and says the peer aborted, which a server
  can't tell from a client that lost what it sent. Rejected: an `on_refused` hook beside the
  handler. A refusal's log line needs the status, and the program has the peer and the time; the
  method and target it would want aren't known for most refusals (a head that doesn't parse
  has none, and its bytes are dropped to make room for the response), so a hook could give no
  more than the value does, and would be a second function value to bind.
- **Error responses** are 400, 431, 501 and 505 as designed, with `Content-Length: 0` and
  `Connection: close`, returned as `Ending::refused` with the parser's error. What was received
  is dropped first, since a head that filled the buffer leaves no room beside it for the
  response's head. A peer that finished sending inside a head (`ended_early`) or a stream error
  gets none, and is the error `serve_connection` returns; a refusal whose send fails returns the
  send's error, since no response went out.
- **A connection that ends after a response ends in stages** (RFC 9112 §9.6): its sending side is
  shut, and what the client still sends is read and dropped, under a deadline (`run_within`), until
  the client finishes, `LINGER_NS` (2 s) pass or `DISCARD_MOST` bytes came. Closing a socket with
  bytes unread resets the connection, and a reset can destroy the response before the client reads
  it, as for a 431 to a head larger than the buffer, whose rest is still arriving.
- **A handler that sends nothing is answered 500 and the connection goes on**, since nothing about
  the connection is wrong; one that fails is answered 500 if it sent nothing, the connection ends,
  and its error is `serve_connection`'s; one that left its body unfinished (a `length` body short, a
  chunked one without `finish_body`) ends the connection with `ended_early`, so the client sees the
  body cut short rather than complete.
- **`Limits.requests`'s last response says `Connection: close`**, so the client knows, rather than
  find the connection closed.
- **100 Continue**: `read_body` sends it when the request expects it, so a handler that reads the
  body needn't call `send_continue`; a handler that answers without reading the body leaves it
  unsent, and the connection then ends rather than wait for a body the client may never send (RFC
  9110 §10.1.1). An HTTP/1.0 request's Expect is ignored, since it can't read a 1xx, and so is any
  expectation but `100-continue`, which the RFC allows (its 417 is a MAY).
- **HTTP/1.0**: a kept-alive client is answered `Connection: keep-alive`, which it needs to keep the
  connection; a chunked body goes to it as it is, until the close.
- **Statuses**: a 1xx other than 101 is informational, written with no body and not the response,
  and never sent to an HTTP/1.0 client; 101 ends HTTP on the connection, so `serve_connection`
  returns after its handler; a body on a 1xx, 204 or 304, and a second response to a request, panic,
  as the program's own mistakes.
- **`http::Error`, the set, isn't declared yet**: each function infers its set (spec §8, Errors,
  rule 5), and none of the server's declares one. Most of the set is `fetch`'s and `tls`'s (Order
  of work, 5), which it is written with.

Tested in tests/cases/Http (Testing 3): server_python_peers, against Python's http.client and raw
sockets (tests/helpers/http_peer.py): keep-alive across requests on one connection; chunked and
length request bodies, a chunked one read 3 bytes at a time; a chunked response and HEAD, also of a `length` body
the handler doesn't write; a handler
that sends nothing and one that fails; four requests pipelined in one send, one with a body its
handler doesn't read; Expect: 100-continue, read and unread; 400 for a broken field, no Host and
both lengths, 431 for a head larger than the buffer and for too many fields, 501 for gzip, 505 for
HTTP/2.0; `Connection: close` from either end; HTTP/1.0, closed and kept alive, with a chunked body
sent until the close; a client that resets its connection inside a head (`net::reset`) and one
that finishes sending there (`ended_early`); and on a server with a 500 ms head deadline and two
requests a connection, the limit, and clients that send nothing, empty lines, or a request and
then nothing (each `idle`), and half a head, or a request and half the next one's head (each
`timed_out`), each closed after the deadline. After each connection the peer asks the server how
it ended, by its port (`/ending/PORT`), and checks the Ending or error: `peer_finished`,
`closed`, each refusal's status and why, the handler's error. small_server runs the design's
server and both ways of stopping, with a kept connection served during the grace period and
closed at its end. misuse/ holds the connection's panics. The
socket cases passed 5 runs in a row with `--fresh`.

## WebSocket

In. It is the one extension of HTTP/1.1 that programs need for traffic both ways on one connection
(RFC 6455), it is small (an upgrade handshake, then frames), and nothing but HTTP/1.1 gives it.

```
namespace websocket {
    union Kind { text, binary }

    struct Socket { conn: *mut http::Connection, client: bool, ... }   // a client masks what it sends

    // The client's handshake on a connection: GET with Upgrade, checked 101 and Sec-WebSocket-Accept.
    fn connect { mut net: Net, mut socket: Socket, conn: *mut http::Connection, host: []u8, target: []u8, protocols: [][]u8 } -> !

    // The server's: for an Exchange whose request asks to upgrade; sends 101.
    fn accept { mut net: Net, mut socket: Socket, mut exchange: http::Exchange, protocol: []u8 } -> !

    // One message: its kind and length, into `into`; fragments joined; pings answered and pongs
    // dropped meanwhile. message_too_large past into.len. Null once the peer closed, after this end
    // answered its close.
    fn receive { mut net: Net, mut socket: Socket, into: []mut u8 } -> !?Message
    struct Message { kind: Kind, len: usize }

    fn send { mut net: Net, mut socket: Socket, kind: Kind, bytes: []u8 } -> !
    fn ping { mut net: Net, mut socket: Socket, bytes: []u8 } -> !

    // Sends a close frame with `code` (RFC 6455 §7.4) and waits for the peer's.
    fn close { mut net: Net, mut socket: Socket, code: u16, reason: []u8 } -> !
}
```

A text message that isn't UTF-8 fails with `invalid_text` and closes with 1007, as the RFC requires.
**One task reads and one writes**: a WebSocket's point is that either end sends at any time, so a
program receives in one task and sends from another; `net::Socket` allows that, and `tls::Stream`
allows one reader and one writer (net.md, TLS, The API). The `Socket` holds a mutex for the frame
writer, since `receive` answers pings, which is a write. **permessage-deflate is out**: it needs
deflate and inflate, which std doesn't have; servers that offer it serve clients that don't ask for
it.

The handshake's key is base64 of SHA-1, so this package adds `base64` (encode and decode, standard and
URL alphabets, into caller buffers) and `sha1` (pure, for this and for nothing security-bearing; SHA-1
is broken for signatures) to std.

### Built

Built (Order of work, 7 and 8) for zultree's M2 (zultree/DESIGN.md), in std/sha1.ctx,
std/base64.ctx, std/random.ctx and std/websocket/, a module (spec §10, Modules) whose api.ctx is
what code outside it names and whose websocket.ctx says it in full, with `take_over` in
std/http.ctx. A socket's receiving and sending sides were split later, by sharing.md's step 4, so
that the tasks that use one are checked:

```text
namespace http {
    struct Upgrade { stream: Stream, buffer: []mut u8, received: usize }
    fn take_over { mut conn: Connection } -> Upgrade
    union Ending { peer_finished, idle, closed, refused{ status: u16, why: error }, upgraded }
}

namespace sha1 {
    struct Sha1 { state: [5]u32, block: [64]u8, filled: usize, length: u64 }
    fn new {} -> Sha1
    fn update { mut sha: Sha1, bytes: []u8 }
    fn finish { sha: Sha1 } -> [20]u8
    fn hash { bytes: []u8 } -> [20]u8
}

namespace base64 {
    enum Alphabet: u8 { standard, url }
    error malformed{ at: usize }
    fn count_encoded { count: usize, pad: bool } -> usize
    fn count_decoded { count: usize } -> usize
    fn encode { bytes: []u8, into: []mut u8, alphabet: Alphabet, pad: bool } -> usize
    fn decode { text: []u8, into: []mut u8, alphabet: Alphabet } -> !usize
}

capability Random { ..os::Random }
namespace random {
    fn fill { mut random: Random, into: []mut u8 }
    struct Generator { key: [8]u32, counter: u64, block: [64]u8, used: usize }
    fn seed { mut random: Random } -> Generator
    fn seed_from { bytes: [32]u8 } -> Generator
    fn generate { mut generator: Generator, into: []mut u8 }
    fn compute_block { key: [8]u32, counter: u32, nonce: [3]u32 } -> [64]u8
}

namespace websocket {
    enum Opcode: u8 { continuation = 0, text = 1, binary = 2, close = 8, ping = 9, pong = 10 }
    struct FrameHead { fin: bool, opcode: Opcode, mask: ?[4]u8, length: u64, size: usize }
    struct Close { code: u16, reason: []u8 }
    fn parse_frame_head { buffer: []u8, masked: bool } -> !?FrameHead
    fn write_frame_head { into: []mut u8, fin: bool, opcode: Opcode, length: u64, mask: ?[4]u8 } -> usize
    fn apply_mask { bytes: []mut u8, mask: [4]u8, offset: u64 }
    fn compute_accept { key: []u8 } -> [28]u8
    fn parse_close { payload: []u8 } -> !Close
    fn write_close { into: []mut u8, code: u16, reason: []u8 } -> usize
    fn is_valid_code { code: u16 } -> bool

    enum Kind: u8 { text, binary }
    union Message { text{ text: utf8::String }, binary{ bytes: []u8 }, close{ code: u16, reason: []u8 } }
    struct Socket { receiver: Receiver, sender: Sender }
    struct Receiver { client: bool, protocol: ?usize, buffer: []mut u8, start: usize, end: usize, ended: bool, mark: ReceiverMark }
    #shared
    type ReceiverMark   // inside: { stream: http::Stream }, the socket's identity
    #shared
    type Sender         // inside: { state: sync::Guarded(SendState), stream: http::Stream }
    fn is_handshake { request: http::Incoming } -> bool
    fn accept { mut net: Net, mut threads: Threads, exchange: http::Exchange, protocol: []u8 } -> !Socket from exchange
    fn connect { mut net: Net, mut threads: Threads, mut random: Random, stream: http::Stream, buffer: []mut u8, host: []u8, target: []u8, protocols: [][]u8, headers: []http::Header } -> !Socket from buffer
    fn receive { mut net: Net, mut threads: Threads, mut receiver: Receiver, mut sender: Sender &into sender, into: []mut u8 } -> !Message from into
    fn send_text { mut net: Net, mut threads: Threads, mut sender: Sender &into sender, text: utf8::String } -> !
    fn send_binary { mut net: Net, mut threads: Threads, mut sender: Sender &into sender, bytes: []u8 } -> !
    fn send_fragment { mut net: Net, mut threads: Threads, mut sender: Sender &into sender, kind: Kind, bytes: []u8, last: bool } -> !
    fn send_ping { mut net: Net, mut threads: Threads, mut sender: Sender &into sender, bytes: []u8 } -> !
    fn close { mut net: Net, mut threads: Threads, mut sender: Sender &into sender, code: u16, reason: utf8::String } -> !
}
```

(api.ctx writes each error set out: `error(net::Error, closed)!` for the sends, and so on.)

Against the design above:

- **The server's half is a handler's, over `take_over`.** A handler answers 101 (`accept` does,
  with the accept key) and calls `http::take_over{ conn = exchange.conn }`, which gives it the
  connection's stream and the part of its buffer the request's head doesn't hold, whose first
  `received` bytes arrived past the head: a client may send its first frame right behind its
  request, in the same packet. The head stays where it is, so `exchange.request` still reads it.
  The handler keeps the connection for as long as it runs, on the connection's thread or with
  tasks it starts; `serve_connection` returns `Ending::upgraded` once it returns, and does nothing
  more with the stream, no linger. Rejected: `serve_connection` returning the stream and the bytes
  in its `Ending`, for the program's connection task to go on with. What the protocol needs from
  the request (its target, the chosen subprotocol) is the handler's, which would have to pass it
  out through a bind, and the program would hold a WebSocket's state in two places. And 101
  without `take_over` still ends the connection as before (closed, with a linger).
- **A handler that fails ends the connection with a linger** now, whether or not it responded:
  `accept`'s refusal (400 or 426, `Connection: close`) is a response followed by the handler's
  error, and closing at once could reset the connection before the client reads it.
- **`accept` takes the exchange read-only**, as `respond` does, and the protocol the handler
  chose, "" for none: the handler reads the offer from the request. `is_handshake` tells a
  handler that serves pages too which requests ask for a WebSocket.
- **`connect` takes a stream and a buffer, not a Connection**: http's client (Order of work, 4)
  isn't built, and a WebSocket client needs only a request's head written (`write_request_head`
  and `put_field`) and a response's parsed, which the core does; its buffer then holds the
  received frames. It takes `Random`, for its key and to seed its masking keys' generator.
- **`receive` gives a `Message`, a union**: `text{ text }` (a `utf8::String`, checked),
  `binary{ bytes }`, slices of `into`, or `close{ code, reason }`, the peer's Close, rather than
  null and a separate place for the code: after it the closing handshake is over. `into.len` is
  the message's limit (`message_too_large`, closed with 1009). A text message is checked as
  UTF-8 once its last fragment is in.
- **`send_text`, `send_binary`, `send_fragment`, `send_ping`** in place of `send{ kind }` and
  `ping`: text takes a `utf8::String`, so what it sends is text by its type; a fragment takes bytes
  and `last`, since a character may be split between fragments.
- **One task receives, any task sends**: a `Socket` is `{ receiver, sender }`, two handles of shared
  types of the module (spec §15, Tasks, rule 10), opaque, which any task may be given. `receive` takes
  the receiver, and panics where another task is receiving from it, or where it is given another
  socket's sender. The sends take the sender, and `receive` too, for the frames it must send. `free`
  ends both. A frame is
  written whole by one task at a time: a send claims the stream in the guarded state
  (`sync::when{ ready = is_free{ _ }, run = claim{ ... } }`, which draws a client's masking key
  there too), writes without the lock, and gives the stream back (`sync::with{ run =
  release{ ... } }`), which wakes the senders that wait. A lock held across the write would leave
  a sender that waits on it unable to be cancelled, as taking a lock can't be; `sync::when` is, so
  a send waiting its turn fails with `task::cancelled` or `task::deadline_passed`, having sent
  nothing, and the task writing can be cancelled too. `receive` sends its pongs and its answering
  Close the same way, so they never land inside another task's frame, only between frames, which
  may be between a message's fragments (RFC 6455 §5.4). A message's fragments are one task's:
  `send_text` while a fragmented message is open panics. The module is trusted to keep the claim:
  only a claimed frame writes to the stream. Sockets take `Threads` as well as `Net`, since `sync::make` and
  `sync::when` do.
- **Closing**: `close` only sends the Close; the peer's answer comes to `receive`, in whichever
  task reads, as `Message::close`. A Close from the peer is answered with its code. After the
  handshake a server's socket shuts its sending side, and a client's waits up to
  `CLOSE_WAIT_NS`, 2 s, for the server to close the TCP connection, as RFC 6455 §7.1.1 asks.
- **Masking keys come from a ChaCha20 generator** (std/random.ctx's `Generator`) that `connect`
  seeds with 32 bytes from the system: unpredictable as RFC 6455 §10.3 asks, without a capability
  in every send, which may be another task's. The key in the handshake is 16 bytes from the
  system itself. Rejected: `Random` in every send (a server's would take it for nothing, and a
  program's writer task would need it), and the system's source for each frame, which needs it too.
- **`random` is new**: std had no source of unpredictable bytes. `Random` is a capability, as
  `Clock` is, over BCryptGenRandom on Windows (linking bcrypt only into a program that reads it)
  and getentropy on Linux and macOS; the interpreter stops the run, since a run there is the same
  each time.

Tested in std/tests (`ctxc test ctxlang/std/tests sha1`, `base64`, `random`, `websocket`):
FIPS 180's examples ("", "abc", 448 and 896 bits, a million `a`s) and every split of one; RFC
4648 §10's vectors both ways, padded and not, both alphabets, and what decode refuses; RFC
8439's ChaCha20 block and keystream vectors; RFC 6455 §1.3's key and §5.7's frames, parsed,
unmasked and written back, the lengths of 7, 16 and 64 bits, and each refusal. Over loopback:
a server and a client of std's, each with a reader and a writer task, the server pushing 100
events from a third task while it echoes, the client sending text, binary, a text in three
fragments with a ping between them, 1 MiB in one frame, 300 KiB in fragments of 10 KiB and a
text whose fragments split a character, then closing; and the same with the server closing
first. Each against a peer written byte by byte in the test: the RFC's handshake with its
masked "Hello" in the same packet, fragments with a ping between them (the pong comes back
first), and an unmasked frame (1002); invalid UTF-8 in a message and in a Close's reason (1007),
a message past the server's limit whole and in fragments (1009), a reserved bit, a stray
continuation, a message inside a message, a Close of one byte and one with code 1005 (1002);
refused handshakes (426 for version 8 with `Sec-WebSocket-Version: 13`, 400 for no key, a short
key, no `Connection: Upgrade`, POST); a client reading the RFC's unmasked frames right behind the
101, through a buffer smaller than they are, answering the ping with a masked pong, and failing
a masked frame with a masked Close of 1002; a client refusing a 404, a wrong accept key and an
extension it didn't offer. Against a peer that parses every frame, a client with three writer
tasks sharing the sender and a reader holding the receiver: 40 messages each of up to 20000
bytes, masked in pieces, while the reader answers 20 pings, every frame whole, each writer's in
order, every pong in order; the client closing while its writers send, and the server closing
while they send, each writer stopping at `closed`, every message it was told it sent arriving and
no byte after the Close; and both ends closing at once, ten times over, one Close leaving the
client. A receiver given with another socket's sender panics, having read nothing. Cases
(tests/cases/StdWebsocket): the sender's and the receiver's state and stream unreachable outside
the module, and neither built by hand there. Against websocat when its path is given (`ctxc test ctxlang/std/tests websocat
-- PATH`): websocat as a client of std's server, and as an echoing server (`mirror:`) for std's
client. Over TLS (tests/cases/Net/tls_websocket): text and 200 KiB of binary echoed, the closing
handshake, and a plain client at a TLS server. Not tested: Python
as a peer (Testing 4 planned one; the peer written in the test speaks the RFC's bytes instead).

Left out, or done leniently, each on purpose:

- **Extensions**, and so permessage-deflate: std has no deflate. No extension is ever offered or
  agreed; a client refuses a 101 that names one, and a server serves a client that offers one
  without it.
- **Pongs reach no one**: `receive` drops them, so a program can't time a ping or see that a peer
  answered one. A program that needs it watches for any message instead.
- **Lengths that aren't minimal are read**: RFC 6455 §5.2 says a sender uses the fewest bytes,
  and `write_frame_head` does, but a 16- or 64-bit length that would fit fewer is accepted, not
  refused.
- **A text message is checked as UTF-8 once it is whole**, not fragment by fragment: a message
  whose first fragment is already invalid is read to its end before it fails with 1007 (§8.1
  allows either).
- **Waits that can't be cancelled while they last**: the waits after a closing handshake or a
  failure, bounded by `CLOSE_WAIT_NS`. (A sender waiting for another task's frame can be: it waits
  in `sync::when`.) A peer that never
  answers a Close is the caller's deadline (`task::run_within`). If a peer stops reading, the
  sending task blocks in its write, and the reading task blocks behind it when it must send a
  pong: the program cancels the sending task to free both.
- **`accept`'s room to receive in is what the request's head leaves of the connection's buffer.**
  A socket's buffer must hold a frame's head (14 bytes, or `open_socket` panics); writing the 101
  needs about 130 bytes of the same space, so a head that leaves less fails `accept` with
  head_too_large before `take_over`, and no client can make the server panic. A check of its own
  in `accept` would say that rather than lean on the 101's size.
- **websocket reaches http's helpers** (`put`, `put_field`, `is_tchar`, `send_to`,
  `receive_from`, `drain`, `finish_sending`), since http has no module boundary yet (friction
  55); websocket's own is std/websocket/api.ctx.
- **Python as a peer** (Testing 4): the byte-by-byte peers in std/tests send the same RFC bytes.
- **websocat**: its two tests skip until its path is given, and haven't run yet: websocat isn't
  installed where this was built.

## Out of scope

Each with its reason; none is "later":

- **HTTP/2.** Multiplexed streams with flow control, HPACK, and a connection-level state machine shared
  by the streams' tasks: a second protocol larger than HTTP/1.1. Every HTTP/2 server serves HTTP/1.1
  to a client that doesn't offer `h2` in ALPN, so nothing on the web is unreachable without it; what is
  lost is gRPC, which requires HTTP/2 and its trailers, and is a protocol of its own over it.
- **HTTP/3.** QUIC over UDP, with TLS 1.3's handshake carried in QUIC's frames rather than records,
  which `tls` doesn't expose (OpenSSL's QUIC is an API of its own, beside the TLS one `tls` binds), and loss
  recovery and congestion control written in ctxlang. Every HTTP/3 server advertises itself over
  HTTP/1.1 or 2 (`Alt-Svc`), so it is never the only way in.
- **Compressed bodies** (`Content-Encoding: gzip`, `br`, and `gzip` as a transfer coding): std has no
  inflate or deflate. A client that doesn't send `Accept-Encoding` gets bodies uncompressed from every
  server that follows RFC 9110; a server sends bodies as they are.
- **`CONNECT` as a server**, a tunnelling proxy: a proxy is a program, and after its 2xx the connection
  is two sockets copied both ways, which `net` does.
- **Range requests** as a feature: `Range` and `Content-Range` are headers a program reads and writes;
  http neither generates 206 nor parses ranges, since what a range addresses is the program's resource.

## Errors

```
namespace http {
    error malformed{ at: usize }        // not HTTP/1.1: the offset in the head, or in a chunked body
    error head_too_large                // a head longer than the connection's buffer
    error too_many_headers              // more fields than the caller's array holds
    error body_too_large                // past read_whole_body's or fetch's limit, or past a `length` body's length
    error unsupported_version           // not HTTP/1.0 or 1.1
    error unsupported_coding            // a transfer coding other than chunked
    error ended_early                   // the connection ended inside a message
    error no_response                   // the connection ended before a byte of a response came
    error unsupported_scheme            // connect: not http, https, ws or wss; fetch: not http or https
    error too_many_redirects
    error insecure_redirect             // fetch: from https to http
    error timed_out                     // serve_connection: a head that began didn't arrive whole within Limits

    type Error = error(tls::Error, url::bad_url, alloc::out_of_memory, malformed, head_too_large, too_many_headers,
                       body_too_large, unsupported_version, unsupported_coding, ended_early, no_response, unsupported_scheme,
                       too_many_redirects, insecure_redirect, timed_out, ..)
}

namespace websocket {
    error handshake_refused{ status: u16 }   // the server didn't answer 101, or answered it wrongly
    error message_too_large
    error invalid_text                       // a text message that isn't UTF-8
    error protocol{ code: u16 }              // the peer broke RFC 6455: the close code this end sent
}
```

Statuses are not errors: 404 and 500 are responses. `tls::truncated` on a body that is `until_close`
over TLS is an error (the body may be cut short by an attacker); on a body whose framing ended first it
isn't seen, since the connection is closed without reading further.

## The interpreter

`url`, the core (heads, framing, chunked), `base64` and `sha1` are pure and run there, which is where
their tests run too. Everything over `net` stops at its first socket call, as net.md says.

## Testing

As net.md's: corpus programs, Python peers from `sys.executable`, ports from 0.

1. **Core, in the interpreter and compiled**: request and status lines and fields, each refusal of the
   parser with its offset, smuggling cases (both length fields, two lengths, obs-fold, a coding before
   chunked), framing for HEAD, 1xx, 204, 304 and HTTP/1.0; the chunked decoder fed a body split at
   every byte boundary; heads written and parsed back; `find_header` with case and repeats;
   `has_token`. URLs: RFC 3986 §5.4's resolution examples, all of them; IPv6 hosts and zones;
   percent-encoding both ways.
2. **Client against Python**: `http.server.ThreadingHTTPServer` with a handler script that answers by
   path: a fixed body, a chunked body, a body until close, HEAD, 204, 304, a 100 then 200, a redirect
   chain across two Python servers, a redirect loop, a redirect to another origin (the test checks
   `Authorization` was dropped), keep-alive with three requests on one connection, `Connection: close`,
   a server that closes mid-body (`ended_early`), one that closes a kept-alive connection between
   requests (`no_response`), one that answers 413 and closes without reading the body, a request on a
   connection with unasked-for bytes. Redirects of each status with GET, HEAD, POST and PUT, the server
   saying which method, body and fields came. Over TLS: the same server wrapped with `ssl` and
   net.md's test certificates, `fetch` with `Trust::roots`, and https to http refused.
3. **Server against Python**: `urllib.request` and `http.client` requests to a ctxlang server: GET,
   POST with a length body and with a chunked body, `Expect: 100-continue`, keep-alive, pipelined
   requests written by a raw Python socket in one send, a head larger than the buffer (431), too many
   fields, a slow client that sends a byte a second past `head_ns` (the connection is closed), a
   handler that doesn't read the body; graceful and immediate shutdown while requests are in flight.
4. **WebSocket**: Python has no WebSocket in its library, so the peer script speaks RFC 6455 itself
   (the handshake with `hashlib.sha1` and `base64`, frames by `struct`): echo both ways, fragmented
   messages, ping and pong, a masked frame from the server refused, a close handshake, a message larger
   than the buffer, a reader task and a writer task on one socket over TLS.
5. **Not tested automatically**: real servers on the internet (one manual test with `CTX_TEST_NETWORK=1`
   fetches a page over https from a public host with `Trust::system`, following its redirect, on each
   platform); throughput and many thousands of connections, which belong to the Evented backend's
   benchmarks.

## Order of work

After net.md's packages 1 to 8 (1, `task::wait_all_for`, for 6), and its 9 to 11 for 5 and after. One sitting each, committed between.

1. **url.** std/url.ctx: `Url`, `parse`, `resolve`, `default_port`, percent encoding, the writer.
   Verified: Testing 1's URL cases, compiled and interpreted. **Built** (URLs, Built).
2. **Heads.** std/http.ctx's core: `Header`, `find_header`, `find_header_from`, `has_token`, head
   parsing for requests and responses with every refusal, head writing. Verified: Testing 1's head
   cases. **Built** (The core, Built).
3. **Bodies.** `Framing` and its decision, `Body`, the chunked decoder and encoder. Verified: Testing
   1's framing and chunked cases, split at every byte. **Built** (The core, Built).
4. **A client over sockets.** `send_request`, `read_response`, `read_whole_body`, keep-alive,
   `no_response`, and `take_over` for a client; the rest of the connection came with the server (6).
   Verified: Testing 2 without TLS or redirects. **Built** (A client's).
5. **From a URL, and fetch.** `Client`, `connect`, `close`, `make_request`, then `fetch` over them
   with its redirect rules, `free_fetched`. `Stream::secure` is built. Verified: Testing 2 whole.
   **Built** (From a URL; Fetch).
6. **The server.** `read_request`, `send_continue`, `send_response`, `serve_connection` with `Limits`
   and its head deadline, `respond`, the error responses. Verified: Testing 3, and the small server
   above compiled as a test. **Built** (Serving, Built), with the connection level it needs (`Stream`
   plain, `Connection`, `open`, `read_body`, `write_body`, `finish_body`, `discard_body`; Connections,
   Built).
7. **base64 and sha1.** std/base64.ctx, std/sha1.ctx. Verified: RFC 4648's and FIPS 180's test vectors,
   interpreted and compiled. **Built** (WebSocket, Built).
8. **WebSocket.** std/websocket/. Verified: Testing 4. **Built** (WebSocket, Built), before the
   client (4), whose handshake it writes with the core.

Each package also updates spec §17's table for what it adds.

## Decisions

1. **Sans-IO core, thin connections.** Parsing and framing take buffers and give slices, so they are
   tested without sockets, run in the interpreter, and serve any transport. Rejected: a parser that
   reads from the socket as it goes, whose every branch then needs a network to test.
2. **The caller's buffer is the head's limit**, and the caller's array the fields' limit. No allocation
   in the connection level; `fetch` and `read_whole_body` take an allocator, and say so.
3. **Methods and field values are bytes.** Methods are an open set of tokens, so a union would need an
   `other` beside every comparison; values are octets.
4. **No pool, no proxy settings, no cookie jar** in http: each is state or policy a program owns.
   Rejected: Go's `Transport`, whose hidden pool and timeouts are its most-asked-about behaviour.
5. **`fetch` follows redirects; connections don't.** Rejected: following at the connection level, where
   the program would lose the 3xx it may want, and a `fetch` that doesn't follow, which would make every
   caller write the rules above.
6. **Deadlines are the caller's** (`task::run_within`), in `fetch`'s callers and inside
   `serve_connection`, on every call a cancel stops. Rejected: socket deadlines (net.md, Timeouts).
   They were tasks, cancelled at the time, until serve measured a thread per waiting call.
7. **The accept loop is the program's** (Serving). Rejected: `http::serve` taking a handler, which
   would call one function value from many tasks at once. Kept with `&thread fn`, which checks a
   value's capabilities and not the places it holds; revisited with a real program's server,
   serve (serve/PLAN.md, Findings 1), and kept: a std `serve` can't start a task per connection
   around a handler passed as a value (spec §15, Tasks, rule 3; friction.md, 51), and the loop it
   would save is where serve counts, refuses and logs its connections.
8. **WebSocket in; HTTP/2, HTTP/3, compression out** (Out of scope).
9. **A URL's parts are slices of its text**, with no storage in `Url`: a zone is a field of its own,
   and empty and absent parts differ by optionals (URLs, Built). Rejected: a `Url` holding a buffer
   for decoded parts, which would make every `Url` large and its copies need care, for a zone that
   is rarely there.
10. **A short `into` panics** in `url`, as in `utf8` (URLs, Built). Rejected: an error, for a size
   the caller can compute before the call.

11. **A head's writer fails when `into` is short**, with `head_too_large` (The core, Built), unlike
   url's: a head's size comes from input, so a short buffer is a run-time case. Rejected: a panic,
   which would make every server size its buffer for the largest head a client could make it send.
12. **The parsers take `mut headers`** (The core, Built), a place whose slice they fill.
13. **The parsers check framing; `frame_*` can't fail** (The core, Built). Rejected: refusals in
   `frame_request`, which has no offsets to give.
14. **A handler is a `&fn`, run on the connection's task** (Serving, Built). Rejected: a `&thread fn`
   handler, which would refuse thread-bound capabilities in a handler that never leaves its thread.
15. **A head's deadline is `run_within`'s, on the connection's own thread** (Serving, Built), so a
   connection holds one thread, idle or busy, and `serve_connection` takes no `Threads`. Rejected: a
   task per head, given the connection and cancelled at the deadline, which was built first
   and held a second thread for each connection waiting for a head (serve/PLAN.md, Findings 2); a
   task per connection that serves it whole, which would put the handler on another thread; and a
   socket deadline (Decision 6).
16. **Whether a response began is the connection's** (Serving, Built). Rejected:
   `Exchange.responded`, which a handler that streams with `send_response` bypasses.
17. **A connection ends after a response in stages**, a lingering close (Serving, Built).
   Rejected: closing at once, whose reset can destroy the response.
18. **A server's response head goes into the buffer's free part, beside the request's head, which
   stays put** (Connections, Built). Rejected:
   a second buffer, which every connection would pay for to serve a client that pipelines more than
   its buffer less a head; and a buffer on `send_response`'s stack, a limit of its own besides the
   caller's.
19. **`serve_connection` returns how the connection ended, an `Ending`; its errors are failures**
   (Serving, Built). A connection idle past its head's deadline with nothing of a next request
   received is `idle`, one with part of a head is `timed_out`, an error. A refusal is
   `Ending::refused{ status, why }`: the response went out, so the server did its job, and a
   client's bad request is a response's status, as a handler's 404 is, not a failure of the
   server's. Rejected: refusals and every deadline as errors, which made each idle browser
   connection a failure and a program map errors back to statuses to log its refusals; a refusal
   as an error that carries the status, which would put a client's mistake among the server's
   failures; and an `on_refused` hook, which could give a log no more than the value does.
20. **`connect` between the connection and `fetch`** (From a URL). Rejected: `fetch` alone, which
   leaves a program that streams a body to write the lookup, TLS and their cleanup itself; a `fetch`
   that hands each piece of the body to a callback, which can't also stream a request's body or keep
   the connection; and `connect` returning a `Client`, whose connection would point to where its TLS
   stream was.
21. **`no_response` is an error of its own** (A client's), so a program can decide to repeat a request.
   Rejected: null, as `read_request` gives, since to a client it is a failure and `try` should pass it
   on; and http repeating the request itself, which only the program knows to be safe.
22. **A failed send leaves the response readable** (A client's). Rejected: `send_request` reading the
   response itself when a send fails, which can't cover a body the program writes.

## Open questions

None: a group's deadline is `task::wait_all_for` (net.md, Order of work, 1), a head's deadline is
`task::run_within`'s on the connection's thread (Serving, Decision 15), and `fetch` without a config trusts the system's roots for
the call (Fetch).
