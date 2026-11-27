
#!/usr/bin/env bash

set -euo pipefail

CTX="kind-cloudlibrary"
NS="library-dev"

BACKUP_NAME="library-$(date -u +%Y%m%d-%H%M%S).dump"

echo "=== Sauvegarde PostgreSQL CloudLibrary ==="
echo "Fichier : $BACKUP_NAME"

kubectl --context "$CTX" -n "$NS" \
  exec deployment/postgres -- \
  pg_dump -U library -d library -Fc |
kubectl --context "$CTX" -n "$NS" \
  exec -i deployment/backend -- \
  python -c '
import sys
import hashlib
from botocore.exceptions import ClientError
from common import storage

s3 = storage()
bucket = "library-backups"
filename = sys.argv[1]

data = sys.stdin.buffer.read()

if not data.startswith(b"PGDMP"):
    raise RuntimeError("Sauvegarde PostgreSQL invalide")

try:
    s3.head_bucket(Bucket=bucket)
except ClientError as error:
    code = error.response["Error"]["Code"]
    if code not in ("404", "NoSuchBucket", "NotFound"):
        raise
    s3.create_bucket(Bucket=bucket)

checksum = hashlib.sha256(data).hexdigest()

s3.put_object(
    Bucket=bucket,
    Key=filename,
    Body=data,
    ContentType="application/octet-stream",
    Metadata={"sha256": checksum}
)

obj = s3.head_object(Bucket=bucket, Key=filename)

if obj["ContentLength"] != len(data):
    raise RuntimeError("Taille de sauvegarde incorrecte")

print("Bucket :", bucket)
print("Objet :", filename)
print("Taille :", len(data), "octets")
print("SHA256 :", checksum)
' "$BACKUP_NAME"

echo "=== Sauvegarde terminee avec succes ==="
