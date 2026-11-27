
#!/usr/bin/env bash

set -euo pipefail

cd "$(dirname "$0")/.."

CTX="kind-cloudlibrary"
NS="monitoring"
DIR="infrastructure/monitoring"

echo "=== Deploiement de la supervision CloudLibrary ==="

kubectl --context "$CTX" create namespace "$NS" \
  --dry-run=client -o yaml |
  kubectl --context "$CTX" apply -f -

# Configuration Prometheus
kubectl --context "$CTX" -n "$NS" create configmap prometheus-config \
  --from-file=prometheus.yml="$DIR/prometheus.k8s.yml" \
  --from-file=alerts.yml="$DIR/alerts.yml" \
  --dry-run=client -o yaml |
  kubectl --context "$CTX" apply -f -

# Configuration Grafana
kubectl --context "$CTX" -n "$NS" create configmap grafana-datasources \
  --from-file=prometheus.yml="$DIR/grafana/datasources/prometheus.yml" \
  --dry-run=client -o yaml |
  kubectl --context "$CTX" apply -f -

kubectl --context "$CTX" -n "$NS" create configmap grafana-dashboard-provider \
  --from-file=provider.yml="$DIR/grafana/dashboards/provider.yml" \
  --dry-run=client -o yaml |
  kubectl --context "$CTX" apply -f -

kubectl --context "$CTX" -n "$NS" create configmap grafana-dashboards \
  --from-file=library.json="$DIR/grafana/dashboards/library.json" \
  --dry-run=client -o yaml |
  kubectl --context "$CTX" apply -f -

# Creation du secret Grafana uniquement si absent
if ! kubectl --context "$CTX" -n "$NS" get secret grafana-secrets >/dev/null 2>&1; then
  GRAFANA_PASSWORD="${GRAFANA_PASSWORD:-}"

  if [ -z "$GRAFANA_PASSWORD" ]; then
    read -r -s -p "Mot de passe Grafana : " GRAFANA_PASSWORD
    echo
  fi

  if [ -z "$GRAFANA_PASSWORD" ]; then
    echo "Erreur : mot de passe vide."
    exit 1
  fi

  kubectl --context "$CTX" -n "$NS" create secret generic grafana-secrets \
    --from-literal=admin-password="$GRAFANA_PASSWORD"

  unset GRAFANA_PASSWORD
fi

# Installation de Prometheus et Grafana
kubectl --context "$CTX" apply -f "$DIR/monitoring.yaml"

# Depots Helm
helm repo add grafana-community \
  https://grafana-community.github.io/helm-charts --force-update

helm repo add grafana \
  https://grafana.github.io/helm-charts --force-update

helm repo update

# Installation de Loki
helm upgrade --install loki grafana-community/loki \
  --kube-context "$CTX" \
  --version 21.6.2 \
  --namespace "$NS" \
  -f "$DIR/loki/loki-values.yaml" \
  --wait --timeout 5m

# Installation de Grafana Alloy
helm upgrade --install alloy grafana/alloy \
  --kube-context "$CTX" \
  --version 1.16.0 \
  --namespace "$NS" \
  -f "$DIR/loki/alloy-values.yaml" \
  --wait --timeout 5m

# Validation des deploiements
for app in prometheus grafana alloy; do
  kubectl --context "$CTX" -n "$NS" rollout status \
    deployment/"$app" --timeout=300s
done

kubectl --context "$CTX" -n "$NS" rollout status \
  statefulset/loki --timeout=300s

echo "=== Etat de la supervision ==="

kubectl --context "$CTX" -n "$NS" get pods
kubectl --context "$CTX" -n "$NS" get svc
kubectl --context "$CTX" -n "$NS" get pvc

echo "=== Supervision deployee avec succes ==="
