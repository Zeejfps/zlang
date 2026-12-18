# A receiver for cases/Net/udp_multicast: `python multicast_peer.py INDEX=ADDRESS ...`, the host's
# interfaces and their addresses. It joins 239.255.77.77 and ff02::4d4d on each, prints the ports it
# receives them on, "PORT4 PORT6" (PORT6 0 without IPv6), and takes datagrams that hold the index of the
# interface they were sent through, until none has come for a second and a half. Then it prints how many
# came, and how many came from another interface: from an address that isn't that one's, or for IPv6,
# whose link-local addresses may be the same on two, with another scope.

import select
import socket
import struct
import sys
import time

sys.stdout.reconfigure(newline="\n")
pairs = [a.split("=", 1) for a in sys.argv[1:]]
v4 = {}
v6 = set()
for index, address in pairs:
    if ":" in address:
        v6.add(int(index))
    else:
        v4.setdefault(int(index), []).append(address)

four = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
four.bind(("", 0))
for addresses in v4.values():
    try:
        four.setsockopt(socket.IPPROTO_IP, socket.IP_ADD_MEMBERSHIP, socket.inet_aton("239.255.77.77") + socket.inet_aton(addresses[0]))
    except OSError:
        pass
sockets = [four]
port6 = 0
if v6:
    six = socket.socket(socket.AF_INET6, socket.SOCK_DGRAM)
    six.bind(("::", 0))
    for index in v6:
        try:
            six.setsockopt(socket.IPPROTO_IPV6, socket.IPV6_JOIN_GROUP, socket.inet_pton(socket.AF_INET6, "ff02::4d4d") + struct.pack("@I", index))
        except OSError:
            pass
    sockets.append(six)
    port6 = six.getsockname()[1]
print(four.getsockname()[1], port6, flush=True)

seen = wrong = 0
end = time.time() + 1.5
while time.time() < end:
    for s in select.select(sockets, [], [], max(0, end - time.time()))[0]:
        data, source = s.recvfrom(64)
        index = int(data)
        seen += 1
        end = time.time() + 1.5
        if s is four:
            wrong += source[0] not in v4.get(index, [])
        else:
            wrong += source[3] != index
print("seen:", seen)
print("from another interface:", wrong, flush=True)
