# A TLS peer for the cases that talk to another implementation of TLS, Python's ssl, which is
# OpenSSL's (cases/Net/tls_python_peers): `python tls_peer.py DATA MODE ...`, where DATA is the
# directory of the test certificates (tests/data/tls). A server listens on 127.0.0.1, port 0,
# and prints its port as its first line; then each peer prints what it saw, lines that start
# with "python".
#
#   server CERT ALPN    serves CERT.pem, with ALPN names ALPN (comma-separated, "-" for none):
#                       receives a line, answers "python got: LINE", then sends close_notify
#                       and waits for the peer's
#   truncate            serves server.pem: sends "bye\n", then closes without close_notify
#   client_auth         serves server.pem to clients with a certificate from the test CA: as
#                       `server`, and says whose certificate it was
#   client PORT ALPN CERT   connects to 127.0.0.1:PORT, trusting the test CA, for `localhost`,
#                       offering ALPN (as `server`'s) and showing CERT.pem ("-" for none):
#                       sends "from python\n", and receives until the peer's close_notify
#   client_abrupt PORT  connects as `client`, sends "partial\n", and finishes sending without
#                       close_notify
#   client_twice PORT CERT  connects as `client` (ALPN "-"), then again offering the session the
#                       first one got, and says whether the second resumed it
#   client_twice12 PORT CERT   client_twice in TLS 1.2, whose session tickets are a server's
#                       state the client keeps
#   client_self PORT CERT   connects as `client`, trusting CERT.pem alone, a self-signed certificate
#                       that names no host, so with no name checked, and showing none
#
# CERT is a name in DATA, or a path without its ".pem" (an absolute one is taken as it is).
#
# A client's handshake that fails because of an alert the server sent prints "python: handshake
# failed: alert N", the alert's number (OpenSSL's message callback sees it); any other failure
# prints "python: handshake failed: REASON", OpenSSL's reason. It ends within 30 seconds whatever
# happens, so a case that fails doesn't leave it running.

import os
import re
import socket
import ssl
import sys

DATA = sys.argv[1]


def path(name):
    return os.path.join(DATA, name)


def say(text):
    print("python: " + text, flush=True)


# OpenSSL's reason for e: its name, or, for a reason Python's table lacks, its text.
def reason(e):
    if getattr(e, "reason", None):
        return e.reason
    found = re.search(r"\] (.*?) \(_ssl", str(e))
    return found.group(1) if found else type(e).__name__


def read_line(conn):
    got = b""
    while not got.endswith(b"\n"):
        data = conn.recv(4096)
        if not data:
            break
        got += data
    return got


def serve(cert, alpn, require_client):
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    context.load_cert_chain(path(cert + ".pem"), path(cert + ".key"))
    if alpn != "-":
        context.set_alpn_protocols(alpn.split(","))
    if require_client:
        context.verify_mode = ssl.CERT_REQUIRED
        context.load_verify_locations(path("ca.pem"))
    listener = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    listener.bind(("127.0.0.1", 0))
    listener.listen(1)
    listener.settimeout(30)
    print(listener.getsockname()[1], flush=True)
    raw, _ = listener.accept()
    raw.settimeout(30)
    try:
        conn = context.wrap_socket(raw, server_side=True, suppress_ragged_eofs=False)
    except (ssl.SSLError, OSError) as e:
        say("handshake failed: " + reason(e))
        raw.close()
        return None
    return conn


def server(cert, alpn, require_client=False):
    conn = serve(cert, alpn, require_client)
    if conn is None:
        return
    try:
        line = read_line(conn)
        who = ""
        if require_client:
            subject = dict(x[0] for x in conn.getpeercert()["subject"])
            who = " from " + subject["commonName"]
        conn.sendall(b"python got: " + line.rstrip(b"\n") + who.encode() + b"\n")
        alpn = conn.selected_alpn_protocol() or "none"
        conn.unwrap()
        say("alpn %s, the peer's close_notify came" % alpn)
    except (ssl.SSLError, OSError) as e:
        say("failed: " + reason(e))
    conn.close()


def truncate():
    conn = serve("server", "-", False)
    if conn is None:
        return
    conn.sendall(b"bye\n")
    conn.close()
    say("closed without close_notify")


# The alerts a client received, by OpenSSL's message callback (SSLContext._msg_callback, which
# CPython has had since 3.8): each one's description, its number.
received_alerts = []


def note_alert(conn, direction, version, content_type, msg_type, data):
    if direction == "read" and content_type == 21 and len(data) >= 2:      # SSL3_RT_ALERT
        received_alerts.append(data[1])


def client_context(alpn, cert):
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT)
    context.load_verify_locations(path("ca.pem"))
    context._msg_callback = note_alert
    if alpn != "-":
        context.set_alpn_protocols(alpn.split(","))
    if cert != "-":
        context.load_cert_chain(path(cert + ".pem"), path(cert + ".key"))
    return context


def connect(port, alpn, cert, context=None, session=None):
    context = context or client_context(alpn, cert)
    raw = socket.create_connection(("127.0.0.1", port), timeout=30)
    try:
        return context.wrap_socket(raw, server_hostname="localhost", suppress_ragged_eofs=False, session=session)
    except (ssl.SSLError, OSError) as e:
        if received_alerts:
            say("handshake failed: alert %d" % received_alerts[-1])
        else:
            say("handshake failed: " + reason(e))
        raw.close()
        return None


def client(port, alpn, cert, context=None):
    conn = connect(port, alpn, cert, context)
    if conn is None:
        return
    try:
        conn.sendall(b"from python\n")
        got = b""
        while True:
            data = conn.recv(4096)
            if not data:
                break
            got += data
        say("received %r, alpn %s, ended with close_notify" % (got.decode(), conn.selected_alpn_protocol() or "none"))
    except (ssl.SSLError, OSError) as e:
        say("failed: " + reason(e))
    conn.close()


def client_twice(port, cert, tls12=False):
    context = client_context("-", cert)
    if tls12:
        context.maximum_version = ssl.TLSVersion.TLSv1_2
    session = None
    for n in ("first", "second"):
        conn = connect(port, "-", cert, context, session)
        if conn is None:
            return
        try:
            conn.sendall(b"from python\n")
            while conn.recv(4096):
                pass
            say("%s connection: resumed %s" % (n, conn.session_reused))
            session = conn.session
        except (ssl.SSLError, OSError) as e:
            say("%s connection failed: %s" % (n, reason(e)))
            conn.close()
            return
        conn.close()


def self_signed_context(cert):
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT)
    context.check_hostname = False
    context.load_verify_locations(path(cert + ".pem"))
    context._msg_callback = note_alert
    return context


def client_abrupt(port):
    conn = connect(port, "-", "-")
    if conn is None:
        return
    conn.sendall(b"partial\n")
    # The socket's own shutdown, without TLS's: then what the peer sent is read, raw, until it
    # closes, so that closing doesn't reset the connection with its tickets unread.
    conn.shutdown(socket.SHUT_WR)
    try:
        while conn.recv(4096):
            pass
    except OSError:
        pass
    conn.close()
    say("finished sending without close_notify")


if __name__ == "__main__":
    mode = sys.argv[2]
    if mode == "server":
        server(sys.argv[3], sys.argv[4])
    elif mode == "truncate":
        truncate()
    elif mode == "client_auth":
        server("server", "-", True)
    elif mode == "client":
        client(int(sys.argv[3]), sys.argv[4], sys.argv[5])
    elif mode == "client_abrupt":
        client_abrupt(int(sys.argv[3]))
    elif mode == "client_twice":
        client_twice(int(sys.argv[3]), sys.argv[4])
    elif mode == "client_twice12":
        client_twice(int(sys.argv[3]), sys.argv[4], True)
    elif mode == "client_self":
        client(int(sys.argv[3]), "-", "-", self_signed_context(sys.argv[4]))
