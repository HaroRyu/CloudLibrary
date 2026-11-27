
#!/usr/bin/env bash

set -euo pipefail

CTX="kind-cloudlibrary"
NS="library-dev"
RESTORE_DB="library_restore_test"
BACKUP_NAME="${1:-}"

if [ -z "$BACKUP_NAME" ]; then
  echo "Usage : bash scripts/restore-db.sh <fichier.dump>"
  exit 1
fi

k() {
  kubectl --context "$CTX" -n "$NS" "$@"
}

echo "=== Test de restauration PostgreSQL ==="
echo "Sauvegarde : $BACKUP_NAME"
echo "Base cible : $RESTORE_DB"

# Verifier que la base temporaire n'existe pas deja
EXISTS=$(k exec deployment/postgres -- \
  psql -U library -d postgres -tAc \
  "SELECT 1 FROM pg_database WHERE datname='$RESTORE_DB';")

if [ "$EXISTS" = "1" ]; then
  echo "Erreur : la base temporaire existe deja."
  echo "Aucune base ne sera supprimee automatiquement."
  exit 1
fi

# Telechargement et verification de la sauvegarde
TMP_FILE=$(mktemp)
trap 'rm -f "$TMP_FILE"' EXIT

k exec deployment/backend -- \
  python -c '
import sys
import hashlib
from common import storage

s3 = storage()
obj = s3.get_object(
    Bucket="library-backups",
    Key=sys.argv[1]
)

data = obj["Body"].read()
expected = obj["Metadata"].get("sha256")
actual = hashlib.sha256(data).hexdigest()

if not expected or actual != expected:
    raise RuntimeError("Erreur integrite SHA256")

if not data.startswith(b"PGDMP"):
    raise RuntimeError("Format PostgreSQL invalide")

print("SHA256 verifie : " + actual, file=sys.stderr)

sys.stdout.buffer.write(data)
' "$BACKUP_NAME" > "$TMP_FILE"

# Creation de la base temporaire
k exec deployment/postgres -- \
  createdb -U library "$RESTORE_DB"

# Restauration sans modifier la base principale
k exec -i deployment/postgres -- \
  pg_restore \
  -U library \
  -d "$RESTORE_DB" \
  --no-owner \
  --no-privileges \
  --single-transaction \
  --exit-on-error < "$TMP_FILE"

echo "=== Tables restaurees ==="

k exec deployment/postgres -- \
  psql -U library -d "$RESTORE_DB" -c '\dt'

# Comparaison des nombres de lignes
echo "=== Comparaison des donnees ==="

for table in books loans users; do

  ORIGINAL=$(k exec deployment/postgres -- \
    psql -U library -d library -tAc \
    "SELECT COUNT(*) FROM $table;")

  RESTORED=$(k exec deployment/postgres -- \
    psql -U library -d "$RESTORE_DB" -tAc \
    "SELECT COUNT(*) FROM $table;")

  echo "$table : original=$ORIGINAL / restaure=$RESTORED"

  if [ "$ORIGINAL" != "$RESTORED" ]; then
    echo "Difference detectee dans $table."
    exit 1
  fi

done

echo "=== Restauration terminee avec succes ==="
