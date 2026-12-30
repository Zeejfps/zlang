# An HTTP server for the case that tests std's http client against another implementation
# (cases/Http/client_python_peers): `python http_server_peer.py DATA` serves on two plain ports
# and a TLS one, all of 127.0.0.1, the last with DATA/server.pem (tests/data/tls), prints the
# three as its first line, and answers by path until its standard input ends. It writes its
# responses byte by byte itself, since most of them are ones http.server wouldn't send.
#
#   /fixed         a Content-Length body, "fixed"
#   /chunked       "one,two,three" in three chunks, with an extension and a trailer
#   /until-close   a body that ends at the close
#   /big           1,000,000 bytes, chunked
#   /204, /304     no body, 304 with a Content-Length
#   /early         100, 103 and then 200, in one send
#   /1.0           an HTTP/1.0 response with a Content-Length
#   /echo          the request: method, target, the fields but Host, Transfer-Encoding and
#                  Connection, and the body
#   /to/STATUS?U   STATUS with Location: U, unescaped, PORT_A and PORT_B in it the two plain ports
#   /nowhere       302 without a Location
#   /cut           a Content-Length of 10, 5 bytes, and the close
#   /cut-head      half a head, and the close
#   /nothing       the close, without a byte
#   /idle          200, kept alive, and the close
#   /extra         200, kept alive, with bytes nobody asked for behind it
#   /refuse        413 once the request's head is read, and the body left unread until the client
#                  is done
#   /slam          413 once the request's head is read, and the close at once
#   /hang          nothing, until the client closes
#   /upgrade       101, with the new protocol's first bytes behind it

import os
import socket
import ssl
import sys
import threading
import urllib.parse

ports = []


class Request:
    def __init__(self, stream):
        line = stream.readline()
        if not line:
            raise EOFError
        self.method, self.target, _ = line.decode("latin-1").split()
        self.fields = []
        while True:
            line = stream.readline()
            if line in (b"\r\n", b""):
                break
            name, value = line.decode("latin-1").split(":", 1)
            self.fields.append((name, value.strip()))

    def field(self, name):
        for n, v in self.fields:
            if n.lower() == name:
                return v
        return None

    def body(self, stream):
        if self.field("transfer-encoding") == "chunked":
            out = b""
            while True:
                size = int(stream.readline(), 16)
                data = stream.read(size + 2)[:-2]
                if size == 0:
                    return out
                out += data
        return stream.read(int(self.field("content-length") or 0))


def reply(body, status="200 OK", more=""):
    return ("HTTP/1.1 %s\r\n%sContent-Length: %d\r\n\r\n" % (status, more, len(body))).encode() + body


def finish(conn):
    """The close, once the client has read everything: this end first, then what it still sends."""
    conn.shutdown(socket.SHUT_WR)
    while conn.recv(65536):
        pass


def answer(conn, stream):
    """One exchange; whether the connection goes on."""
    r = Request(stream)
    path = r.target.split("?")[0]
    if path == "/refuse":
        conn.sendall(reply(b"too large", "413 Content Too Large"))
        finish(conn)
        return False
    if path == "/slam":
        conn.sendall(reply(b"too large", "413 Content Too Large"))
        return False
    body = r.body(stream)
    if path == "/fixed":
        whole = reply(b"fixed")
        conn.sendall(whole[:-5] if r.method == "HEAD" else whole)
    elif path == "/chunked":
        conn.sendall(b"HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n4;x=y\r\none,\r\n4\r\ntwo,\r\n")
        conn.sendall(b"5\r\nthree\r\n0\r\nX-Trailer: t\r\n\r\n")
    elif path == "/until-close":
        conn.sendall(b"HTTP/1.1 200 OK\r\n\r\nto the end")
        return False
    elif path == "/big":
        conn.sendall(b"HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n")
        for _ in range(100):
            conn.sendall(b"2710\r\n" + b"0123456789" * 1000 + b"\r\n")
        conn.sendall(b"0\r\n\r\n")
    elif path == "/204":
        conn.sendall(b"HTTP/1.1 204 No Content\r\n\r\n")
    elif path == "/304":
        conn.sendall(b"HTTP/1.1 304 Not Modified\r\nContent-Length: 5\r\n\r\n")
    elif path == "/early":
        conn.sendall(b"HTTP/1.1 100 Continue\r\n\r\nHTTP/1.1 103 Early Hints\r\nLink: </a>\r\n\r\n" + reply(b"at last"))
    elif path == "/1.0":
        conn.sendall(b"HTTP/1.0 200 OK\r\nContent-Length: 3\r\n\r\nold")
        return False
    elif path == "/echo":
        fields = ["%s=%s" % f for f in r.fields if f[0].lower() not in ("host", "transfer-encoding", "connection")]
        text = "%s %s [%s] '%s'" % (r.method, r.target, ", ".join(fields), body.decode())
        conn.sendall(reply(text.encode()))
    elif path.startswith("/to/"):
        to = urllib.parse.unquote(r.target.split("?", 1)[1]).replace("PORT_A", str(ports[0])).replace("PORT_B", str(ports[1]))
        conn.sendall(reply(b"moved", path[4:] + " Moved", "Location: %s\r\n" % to))
    elif path == "/nowhere":
        conn.sendall(reply(b"nowhere", "302 Found"))
    elif path == "/cut":
        conn.sendall(b"HTTP/1.1 200 OK\r\nContent-Length: 10\r\n\r\n12345")
        return False
    elif path == "/cut-head":
        conn.sendall(b"HTTP/1.1 200 OK\r\nContent-Le")
        return False
    elif path == "/nothing":
        return False
    elif path == "/idle":
        conn.sendall(reply(b"idle"))
        return False
    elif path == "/extra":
        conn.sendall(reply(b"extra") + b"HTTP/1.1 408 Request Timeout\r\n\r\n")
    elif path == "/hang":
        while conn.recv(4096):
            pass
        return False
    elif path == "/upgrade":
        conn.sendall(b"HTTP/1.1 101 Switching Protocols\r\nUpgrade: x\r\nConnection: Upgrade\r\n\r\nhello")
        finish(conn)
        return False
    else:
        conn.sendall(reply(b"no such path", "404 Not Found"))
    return (r.field("connection") or "").lower() != "close"


def serve(conn, context):
    stream = None
    try:
        conn.settimeout(30)
        if context:
            conn = context.wrap_socket(conn, server_side=True)
        stream = conn.makefile("rb")
        try:
            while answer(conn, stream):
                pass
        except EOFError:
            pass
        if context:
            conn = conn.unwrap()
    except (OSError, ValueError):
        pass
    finally:
        # The socket closes once nothing made of it is open.
        if stream:
            stream.close()
        conn.close()


def accept(listener, context):
    while True:
        conn, _ = listener.accept()
        threading.Thread(target=serve, args=(conn, context), daemon=True).start()


tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
tls.load_cert_chain(os.path.join(sys.argv[1], "server.pem"), os.path.join(sys.argv[1], "server.key"))
tls.set_alpn_protocols(["h2", "http/1.1"])
for context in (None, None, tls):
    listener = socket.create_server(("127.0.0.1", 0))
    ports.append(listener.getsockname()[1])
    threading.Thread(target=accept, args=(listener, context), daemon=True).start()
print(*ports, flush=True)
sys.stdin.read()
