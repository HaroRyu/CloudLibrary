# CloudLibrary

Application cloud-native de gestion de bibliothèque — projet de validation du bloc BC3, Expert en ingénierie des données.

## Objectif

CloudLibrary permet de gérer un catalogue de livres, leurs couvertures, les emprunts et les retours, ainsi que de générer des rapports PDF en arrière-plan. Le projet privilégie la qualité de la chaîne de déploiement et d'exploitation plutôt que la richesse fonctionnelle.

## Architecture

```mermaid
flowchart TD
    U[Navigateur] -->|HTTPS| T[Traefik]
    T --> F[Nginx / Frontend HTML CSS JS]
    F --> B[FastAPI]
    B --> P[(PostgreSQL)]
    B --> M[(MinIO / S3)]
    B --> R[(Redis)]
    R --> W[Worker Celery]
    W --> P
    W --> M
    B -->|Metrics| PR[Prometheus]
    A[Alloy] -->|Logs| L[Loki]
    G[Grafana] --> PR
    G --> L
```

Le frontend, le backend et le worker disposent de leurs propres images Docker. PostgreSQL stocke les données métier, Redis assure la file de messages et MinIO stocke les couvertures, les rapports et les sauvegardes. Le backend utilise JWT et Argon2 pour l'authentification.

## Prérequis

- Docker avec conteneurs Linux et Docker Compose v2.
- Python 3.12, Git et Bash (Git Bash sous Windows).
- Pour Kubernetes : Kind, kubectl, Helm et OpenSSL.
- Pour le déploiement IaC : Terraform.
- Une connexion Internet pour télécharger les images et dépendances.

Les commandes suivantes sont à exécuter depuis la racine du dépôt. Le projet est conçu pour un environnement pédagogique local, non exposé publiquement.

## 1. Démarrage avec Docker Compose

```bash
python scripts/init-env.py
docker compose up -d --build
docker compose ps
```

Ouvrir http://localhost:8080. Les identifiants de démonstration `ADMIN_USER` et `ADMIN_PASSWORD` sont dans le fichier `.env` généré localement. Ne jamais publier ce fichier. Le script ne remplace pas un `.env` existant.

Pour effectuer un test fonctionnel complet :

```bash
python scripts/smoke.py
```

Le test vérifie la disponibilité, l'authentification, la création d'un livre, l'emprunt et le retour, le stockage objet et la génération PDF. Il crée des données de test.

Pour arrêter Compose sans supprimer les volumes :

```bash
docker compose down
```

Ne pas utiliser `down -v` sur un environnement dont les données doivent être conservées.

## 2. Déploiement Kubernetes local

Arrêter Compose si ses ports entrent en conflit avec les port-forwards Kubernetes. Démarrer Docker, puis :

```bash
python scripts/init-env.py
bash scripts/deploy-local.sh
kubectl --context kind-cloudlibrary -n library-dev get pods,svc,pvc,hpa,ingress
kubectl --context kind-cloudlibrary -n monitoring get pods,pvc
```

Le script installe ou réutilise le cluster Kind, construit et charge les images, installe Metrics Server et Traefik, prépare les namespaces et les secrets, configure TLS et déploie l'application et la supervision. Il vise à conserver les volumes et secrets existants.

Les namespaces `library-test` et `library-prod` sont réservés ; seul `library-dev` héberge l'application dans la démonstration locale.

### Accès HTTPS

Ajouter une entrée `127.0.0.1 library.local` dans le fichier hosts du système, si nécessaire. Pour que le navigateur reconnaisse le certificat local, importer uniquement le certificat public de l'autorité locale `infrastructure/security/tls/ca.crt` dans le magasin de confiance du poste de démonstration, après vérification de son origine. Ne jamais importer ou diffuser la clé privée.

```bash
kubectl --context kind-cloudlibrary -n traefik port-forward svc/traefik 8443:443
```

Ouvrir https://library.local:8443. Garder le terminal du port-forward ouvert.

### Tests fonctionnels Kubernetes

Dans un terminal séparé, si le port 8080 est libre :

```bash
kubectl --context kind-cloudlibrary -n library-dev port-forward svc/frontend 8080:8080
```

Puis, dans un autre terminal :

```bash
python scripts/smoke.py
```

Ce test passe directement par le service frontend, et ne constitue pas un test TLS de l'Ingress.

## 3. Infrastructure as Code

Alternative au lancement direct de `deploy-local.sh` :

```bash
terraform -chdir=infrastructure/terraform init
terraform -chdir=infrastructure/terraform validate
terraform -chdir=infrastructure/terraform plan
terraform -chdir=infrastructure/terraform apply
terraform -chdir=infrastructure/terraform output
```

Terraform orchestre le déploiement local au moyen de `terraform_data`, d'un provisioner et des scripts et manifestes versionnés. Ce modèle ne correspond pas à un provisionnement cloud entièrement déclaré avec des providers Terraform. Un plan sans changement confirme la stabilité des déclencheurs Terraform, pas l'absence de dérive de toutes les ressources Kubernetes.

Ne pas supprimer le cluster Kind ni ses volumes pour une simple vérification : cela peut entraîner une perte de données.

## 4. Observabilité

La supervision Kubernetes comprend Prometheus, Grafana, Loki et Alloy. Pour accéder aux interfaces, dans deux terminaux distincts :

```bash
kubectl --context kind-cloudlibrary -n monitoring port-forward svc/prometheus 9090:9090
```

```bash
kubectl --context kind-cloudlibrary -n monitoring port-forward svc/grafana 3000:3000
```

- Prometheus : http://localhost:9090/targets et http://localhost:9090/alerts.
- Grafana : http://localhost:3000, dashboard CloudLibrary — Supervision.
- Loki : Grafana → Explore → Loki.

Le mot de passe Grafana initial provient de `GRAFANA_PASSWORD` lors de la création du Secret ; un Secret préexistant est conservé. Ne jamais afficher sa valeur dans des captures destinées au rapport.

Exemples de requêtes :

```promql
up{job="library"}
```

```promql
1000 * histogram_quantile(0.95, sum by (le) (rate(http_request_duration_highr_seconds_bucket{job="library"}[5m])))
```

```logql
{namespace="library-dev", app="backend"} |= "Authentication failed"
```

L'alerte `LibraryApiDown` a été testée lors d'une indisponibilité simulée puis d'un retour à l'état normal. Les métriques de collecte ne remplacent pas une mesure de disponibilité de bout en bout.

## 5. Sécurité et sauvegardes

L'accès externe est protégé par TLS avec une autorité de certification locale. Les secrets sont générés localement, injectés dans Kubernetes et exclus de Git. Le backend et le worker s'exécutent sans privilèges root ; les accès Kubernetes ont fait l'objet de vérifications RBAC. Les événements d'authentification sont journalisés.

Sauvegarde PostgreSQL vers MinIO :

```bash
bash scripts/backup-db.sh
```

Restauration de contrôle vers une base de test (remplacer le nom par celui de la sauvegarde créée) :

```bash
bash scripts/restore-db.sh NOM_DE_LA_SAUVEGARDE.dump
```

La procédure a été testée avec vérification SHA256 et comparaison des nombres de lignes. La sauvegarde reste dans le même environnement local : elle ne remplace pas une copie hors site.

## 6. CI/CD

Le workflow `.github/workflows/ci-cd.yml` se déclenche sur push et pull request vers `main`, ainsi que manuellement. Il prévoit :

1. Lint et tests fonctionnels Docker Compose sur Ubuntu.
2. Construction des trois images, scan Trivy bloquant et publication GHCR avec le SHA du commit (sur main, hors pull request).
3. Reconstruction d'un cluster Kind temporaire, déploiement des images publiées et tests fonctionnels.

**État actuel :** le premier job de validation a réussi. Le premier scan frontend a bloqué six vulnérabilités HIGH de libxml2 ; une mise à jour corrective a été vérifiée localement. La deuxième exécution du workflow a encore échoué, pour une cause restant à diagnostiquer. La publication complète GHCR et le déploiement continu ne sont donc pas encore validés.

Les déploiements applicatifs backend, frontend et worker suivent une stratégie de remplacement progressif lorsqu'ils sont configurés en RollingUpdate ; les services à stockage persistant peuvent employer Recreate. Voir les manifestes pour la configuration exacte.

## 7. Optimisation et FinOps

Deux optimisations ont été réalisées : séparation des dépendances Python des images backend/worker et ajustement des réservations CPU/RAM Kubernetes. Les résultats avant/après et les hypothèses de coûts sont disponibles dans [docs/finops/finops-report.md](docs/finops/finops-report.md).

Les benchmarks k6 ciblent `/api/health` et ne représentent pas une charge métier complète. Les coûts cloud sont des estimations, pas des factures réelles.

## Organisation du dépôt

| Dossier ou fichier | Rôle |
|---|---|
| `frontend/` | Interface et configuration Nginx |
| `backend/` | API FastAPI et accès aux services |
| `worker/` | Traitement asynchrone PDF |
| `compose.yaml` | Déploiement Docker local |
| `infrastructure/kubernetes/` | Cluster et manifestes applicatifs |
| `infrastructure/terraform/` | Automatisation IaC locale |
| `infrastructure/monitoring/` | Métriques, logs, dashboards et alertes |
| `scripts/` | Déploiement, TLS, tests, sauvegardes |
| `.github/workflows/` | Pipeline CI/CD |
| `docs/` | Validation et mesures FinOps |

## Limites et validation

MinIO simule localement un stockage objet cloud ; aucun IAM de fournisseur cloud n'est déployé. L'acceptation de cette approche locale reste à confirmer auprès de l'enseignant si elle n'a pas déjà été obtenue. Le chiffrement disque hôte ne constitue pas un chiffrement natif des Secrets etcd, et TLS externe ne signifie pas que tous les flux internes sont chiffrés. Le cluster mono-nœud n'offre pas une haute disponibilité en cas de perte du nœud.

Consulter [docs/VALIDATION.md](docs/VALIDATION.md) pour les preuves, les points restant à valider et les correspondances ISO 27001.
