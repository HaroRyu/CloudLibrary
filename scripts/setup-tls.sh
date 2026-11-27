
#!/usr/bin/env bash

set -euo pipefail

cd "$(dirname "$0")/.."

CTX="kind-cloudlibrary"
NS="library-dev"
DIR="infrastructure/security/tls"

mkdir -p "$DIR"
umask 077

# Generation de l'autorite de certification locale
if [ ! -f "$DIR/ca.key" ] && [ ! -f "$DIR/ca.crt" ]; then

  openssl genrsa -out "$DIR/ca.key" 4096

  MSYS_NO_PATHCONV=1 openssl req -x509 -new -sha256 \
    -key "$DIR/ca.key" \
    -days 365 \
    -out "$DIR/ca.crt" \
    -subj "/CN=CloudLibrary Local CA" \
    -addext "basicConstraints=critical,CA:TRUE" \
    -addext "keyUsage=critical,keyCertSign,cRLSign"

fi

# Verification de la presence des fichiers CA
if [ ! -f "$DIR/ca.key" ] || [ ! -f "$DIR/ca.crt" ]; then
  echo "Erreur : fichiers CA incomplets."
  exit 1
fi

# Generation du certificat serveur si necessaire
if [ ! -f "$DIR/library.key" ] || \
   [ ! -f "$DIR/library.crt" ]; then

  openssl genrsa -out "$DIR/library.key" 2048

  MSYS_NO_PATHCONV=1 openssl req -new \
    -key "$DIR/library.key" \
    -out "$DIR/library.csr" \
    -subj "/CN=library.local"

  cat > "$DIR/library.ext" <<'EOF'
basicConstraints=critical,CA:FALSE
keyUsage=critical,digitalSignature,keyEncipherment
extendedKeyUsage=serverAuth
subjectAltName=DNS:library.local
EOF

  openssl x509 -req \
    -in "$DIR/library.csr" \
    -CA "$DIR/ca.crt" \
    -CAkey "$DIR/ca.key" \
    -CAcreateserial \
    -out "$DIR/library.crt" \
    -days 365 \
    -sha256 \
    -extfile "$DIR/library.ext"

fi

# Validation du certificat
openssl verify \
  -CAfile "$DIR/ca.crt" \
  -purpose sslserver \
  -verify_hostname library.local \
  "$DIR/library.crt"

# Creation ou actualisation du Secret TLS
kubectl --context "$CTX" -n "$NS" create secret tls library-tls \
  --cert="$DIR/library.crt" \
  --key="$DIR/library.key" \
  --dry-run=client -o yaml |
  kubectl --context "$CTX" apply -f -

echo "=== Configuration TLS terminee avec succes ==="
