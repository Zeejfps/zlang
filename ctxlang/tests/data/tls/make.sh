#!/usr/bin/env bash
# Makes the certificates the TLS cases use (cases/Net/tls_*; docs/todo/net.md, Testing 5), with
# the `openssl` command, 3.4 or later (for x509's -not_before and -not_after). Run it from
# anywhere; it writes beside itself, and its output is checked in, so the cases never run it.
# In Git Bash on Windows, keep MSYS from taking `-subj /CN=...` for a path:
#
#   PATH=/g/Dev/msys64/mingw64/bin:$PATH MSYS2_ARG_CONV_EXCL='*' bash ctxlang/tests/data/tls/make.sh
#
#   ca.pem, ca.key                  "ctxlang test CA", which the cases trust (Trust::roots)
#   server.pem, server.key          localhost, 127.0.0.1 and ::1, from the test CA
#   expired.pem, expired.key        the same names, from the test CA, valid only in 2000
#   wrong_name.pem, wrong_name.key  other.example, from the test CA
#   untrusted_ca.pem                "ctxlang untrusted CA", which no case trusts
#   untrusted.pem, untrusted.key    localhost and 127.0.0.1, from the untrusted CA
#   client.pem, client.key          "ctxlang test client", for client authentication, from the test CA
#   cn_only.pem, cn_only.key        CN=localhost and no subjectAltName, from the test CA: no name at all,
#                                   since a subject's CN is never one
#   partial_wildcard.pem, .key      a*.ctxlang.example, a wildcard of part of a label, from the test CA
#   fetching.pem, fetching.key      localhost, 127.0.0.1, for servers and clients, from the untrusted
#                                   CA, which isn't sent with it: its AIA and CRL point at
#                                   http://127.0.0.1:47321/, where a case listens and never answers,
#                                   so that an operating system's verifier waits there
#   encrypted.key                   server.key, encrypted with the passphrase "secret"
#
# Every key is P-256, and every certificate but the expired one is valid for 100 years from
# when the script ran.
set -e
cd "$(dirname "${BASH_SOURCE[0]}")"
DAYS=36500
T=$(mktemp -d .make.XXXXXXXX)
trap 'rm -rf "$T"' EXIT

key() { openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out "$1" 2>/dev/null; }

# A CA: its key and a self-signed certificate.
make_ca() {
    key "$1.key"
    openssl req -new -x509 -key "$1.key" -subj "/CN=$2" -days $DAYS -sha256 \
        -addext "basicConstraints = critical, CA:TRUE" -addext "keyUsage = critical, keyCertSign, cRLSign" \
        -out "$1.pem"
}

# A leaf: NAME, its subject's CN, its subjectAltName, its extended key usage, the CA that signs
# it, more lines for its extensions ("" for none), then the x509 command's dates.
make_leaf() {
    local name=$1 cn=$2 san=$3 eku=$4 ca=$5 more=$6
    shift 6
    key "$name.key"
    openssl req -new -key "$name.key" -subj "/CN=$cn" -out "$T/$name.csr"
    {
        echo "basicConstraints = critical, CA:FALSE"
        echo "keyUsage = critical, digitalSignature"
        echo "extendedKeyUsage = $eku"
        echo "authorityKeyIdentifier = keyid"
        echo "subjectKeyIdentifier = hash"
        if [ -n "$san" ]; then echo "subjectAltName = $san"; fi
        if [ -n "$more" ]; then printf '%s\n' "$more"; fi
    } > "$T/$name.ext"
    openssl x509 -req -in "$T/$name.csr" -CA "$ca.pem" -CAkey "$ca.key" -set_serial "0x$(openssl rand -hex 8)" \
        -sha256 -extfile "$T/$name.ext" "$@" -out "$name.pem" 2>/dev/null
}

make_ca ca "ctxlang test CA"
make_ca "$T/untrusted_ca" "ctxlang untrusted CA"
cp "$T/untrusted_ca.pem" untrusted_ca.pem

make_leaf server localhost "DNS:localhost, IP:127.0.0.1, IP:::1" serverAuth ca "" -days $DAYS
make_leaf expired localhost "DNS:localhost, IP:127.0.0.1, IP:::1" serverAuth ca "" \
    -not_before 20000101000000Z -not_after 20001231235959Z
make_leaf wrong_name other.example "DNS:other.example" serverAuth ca "" -days $DAYS
make_leaf untrusted localhost "DNS:localhost, IP:127.0.0.1" serverAuth "$T/untrusted_ca" "" -days $DAYS
make_leaf client "ctxlang test client" "" clientAuth ca "" -days $DAYS
make_leaf cn_only localhost "" serverAuth ca "" -days $DAYS
make_leaf partial_wildcard a.ctxlang.example "DNS:a*.ctxlang.example" serverAuth ca "" -days $DAYS
make_leaf fetching localhost "DNS:localhost, IP:127.0.0.1" "serverAuth, clientAuth" "$T/untrusted_ca" \
    "$(printf '%s\n' "authorityInfoAccess = caIssuers;URI:http://127.0.0.1:47321/ca.crt" "crlDistributionPoints = URI:http://127.0.0.1:47321/ca.crl")" -days $DAYS
openssl pkey -in server.key -aes256 -passout pass:secret -out encrypted.key

echo "made: $(ls *.pem *.key | tr '\n' ' ')"
