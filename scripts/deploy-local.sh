#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

# CloudLibrary : deploiement local non destructif (Windows / Git Bash).
cluster=cloudlibrary
ctx=kind-cloudlibrary
ns=library-dev
metrics_version=v0.9.1
traefik_chart=43.0.0
minio_image=cgr.dev/chainguard/minio:latest

for tool in docker kind kubectl helm; do
  command -v "$tool" >/dev/null || { echo "Outil manquant : $tool" >&2; exit 1; }
done
docker info >/dev/null
[[ -f .env ]] || { echo 'Executer python scripts/init-env.py avant le deploiement.' >&2; exit 1; }
set -a
source .env
set +a
: "${POSTGRES_PASSWORD:?}" "${JWT_SECRET:?}" "${ADMIN_USER:?}" "${ADMIN_PASSWORD:?}" "${S3_ACCESS_KEY:?}" "${S3_SECRET_KEY:?}"

k() { kubectl --context "$ctx" "$@"; }
echo '[1/7] Cluster Kind'
if ! kind get clusters | grep -qx "$cluster"; then
  kind create cluster --name "$cluster" --image kindest/node:v1.37.0 --config infrastructure/kubernetes/kind.yaml
fi
k wait --for=condition=Ready nodes --all --timeout=300s
# La ConfigMap Nginx actuelle utilise cette adresse DNS.
dns=$(k -n kube-system get svc kube-dns -o jsonpath='{.spec.clusterIP}')
[[ "$dns" == 10.96.0.10 ]] || { echo "DNS inattendu : $dns. Adapter le resolver dans app.yaml." >&2; exit 1; }

# Exporter une seule plateforme pour eviter les erreurs de digest Kind.
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
load_image() {
  docker save --platform linux/amd64 -o "$tmp/image.tar" "$1"
  kind load image-archive "$tmp/image.tar" --name "$cluster"
  rm -f "$tmp/image.tar"
}
echo '[2/7] Images Docker'
for component in backend worker frontend; do
  image="cloudlibrary-$component:local"
  docker build --platform linux/amd64 -f "$component/Dockerfile" -t "$image" .
  load_image "$image"
done
# Reutiliser MinIO deja importe ; ne pas mettre a niveau son image latest inutilement.
if ! docker exec "$cluster-control-plane" crictl images | grep -E '^cgr\.dev/chainguard/minio[[:space:]]+latest([[:space:]]|$)' >/dev/null; then
  if ! docker image inspect "$minio_image" >/dev/null 2>&1; then
    docker pull --platform linux/amd64 "$minio_image"
  fi
  load_image "$minio_image"
fi

echo '[3/7] Metrics Server'
if ! k -n kube-system get deployment metrics-server >/dev/null 2>&1; then
  k apply -f "https://github.com/kubernetes-sigs/metrics-server/releases/download/$metrics_version/components.yaml"
fi
# Exception TLS reservee au cluster local Kind.
if ! k -n kube-system get deployment metrics-server -o jsonpath='{.spec.template.spec.containers[0].args}' | grep -F -- '--kubelet-insecure-tls' >/dev/null; then
  k -n kube-system patch deployment metrics-server --type=json -p='[{"op":"add","path":"/spec/template/spec/containers/0/args/-","value":"--kubelet-insecure-tls"}]'
fi
k -n kube-system rollout status deployment/metrics-server --timeout=300s

echo '[4/7] Traefik'
helm repo add traefik https://helm.traefik.io/traefik --force-update
helm repo update traefik
helm upgrade --install traefik traefik/traefik --version "$traefik_chart" \
  --kube-context "$ctx" --namespace traefik --create-namespace \
  --set service.spec.type=ClusterIP \
  --set providers.kubernetesIngress.enabled=true
k -n traefik rollout status deployment/traefik --timeout=300s

echo '[5/7] Namespaces et secrets'
for namespace in library-dev library-test library-prod; do
  k create namespace "$namespace" --dry-run=client -o yaml | k apply -f -
done
# Conserver les identifiants existants : les changer pourrait casser PostgreSQL ou MinIO.
if k -n "$ns" get secret library-secrets >/dev/null 2>&1; then
  echo 'Secret library-secrets existant conserve.'
else
  k -n "$ns" create secret generic library-secrets \
    --from-literal=DATABASE_URL="postgresql://library:$POSTGRES_PASSWORD@postgres:5432/library" \
    --from-literal=POSTGRES_PASSWORD="$POSTGRES_PASSWORD" --from-literal=JWT_SECRET="$JWT_SECRET" \
    --from-literal=ADMIN_USER="$ADMIN_USER" --from-literal=ADMIN_PASSWORD="$ADMIN_PASSWORD" \
    --from-literal=S3_ACCESS_KEY="$S3_ACCESS_KEY" --from-literal=S3_SECRET_KEY="$S3_SECRET_KEY"
fi

# Configuration TLS avant le deploiement applicatif
bash scripts/setup-tls.sh

echo '[6/7] Application CloudLibrary'

k -n "$ns" apply --dry-run=server -f infrastructure/kubernetes/app.yaml >/dev/null
k -n "$ns" apply -f infrastructure/kubernetes/app.yaml

for app in postgres redis minio backend worker frontend; do
  if [[ "$app" =~ ^(backend|worker|frontend)$ ]]; then
    k -n "$ns" rollout restart deployment/"$app"
  fi
  k -n "$ns" rollout status deployment/"$app" --timeout=300s
done

k -n "$ns" get pods,svc,pvc,hpa,ingress

echo '[7/7] Supervision CloudLibrary'
bash scripts/deploy-monitoring.sh

printf '\nDeploiement termine. Acces local (dans un autre terminal) :\n'
printf 'kubectl --context %s -n traefik port-forward svc/traefik 8443:443\n' "$ctx"
printf 'https://library.local:8443 (entree hosts Windows requise)\n'

