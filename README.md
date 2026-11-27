# CloudLibrary

Application pédagogique de gestion de bibliothèque — projet BC3. Architecture locale cloud-native, sans abonnement cloud. À faire valider par l'enseignant.

## Démarrage sous Windows 11

1. Extraire le ZIP. Ouvrir le dossier **CloudLibrary** dans VS Code. Démarrer Docker Desktop (conteneurs Linux).
2. Dans le terminal Git Bash, à la racine du projet :

```bash
python scripts/init-env.py
docker compose up -d --build
docker compose ps
```

3. Ouvrir http://localhost:8080. Dans `.env`, lire `ADMIN_USER` et `ADMIN_PASSWORD` pour se connecter. Ne pas partager ce fichier ni sa capture d'écran.
4. Ajouter un livre, une couverture JPEG/PNG, emprunter, rendre, puis générer un PDF.
5. Test automatique (crée un livre de test) : `python scripts/smoke.py`.
6. Pour arrêter sans effacer : `docker compose down`. Ne pas utiliser `down -v` sauf si tu veux supprimer les données.

Si erreur : `docker compose ps`, puis `docker compose logs --tail=80 backend worker frontend`. Les premiers builds exigent Internet. Les commandes ne doivent pas être lancées depuis un sous-dossier.

## Organisation

- `frontend/` : interface HTML/CSS/JS et proxy Nginx. Choix volontaire sans React pour la simplicité.
- `backend/` : API FastAPI, SQL paramétré PostgreSQL, JWT, Argon2, métriques.
- `worker/` : Celery consomme Redis, génère un rapport PDF, le dépose dans MinIO.
- `compose.yaml` : six services applicatifs, volumes persistants, réseau privé et monitoring optionnel.
- `infrastructure/kubernetes/` : manifests Kind, services, PVC, HPA, ingress.
- `infrastructure/terraform/` : orchestration locale via Terraform (provisioner, pas un provider cloud).
- `.github/workflows/` : contrôle syntaxique, smoke test, scan et publication d'images, déploiement sur cluster de test éphémère.
- `docs/` : plan de validation et limites.

Flux : navigateur → Nginx → FastAPI → PostgreSQL / MinIO / Redis → Celery → MinIO. Seul le frontal est accessible sur le port 8080 ; la console MinIO est accessible en local sur 9001.

MVP : un compte de démonstration généré localement, trois entités (users, books, loans). Chaque livre correspond à un exemplaire. Pas de séparation bibliothécaire/adhérent, inscription publique ou suppression de livres dans cette version. Pas de données personnelles réelles.

## Monitoring (optionnel après validation du MVP)

```bash
docker compose --profile monitoring up -d
```

Prometheus : http://localhost:9090 ; Grafana : http://localhost:3000 (admin / `GRAFANA_PASSWORD` dans `.env`). Dashboard CloudLibrary provisionné. Générer du trafic pour visualiser les métriques. Alerte consultable dans Prometheus. Logs : `docker compose logs backend worker`.

## Kubernetes (à faire après Docker Compose)

Installer Kind, kubectl, Terraform, puis arrêter Compose pour éviter les conflits de ports. Le script Bash crée le cluster, les namespaces et les secrets et charge les images locales.

```bash
bash scripts/deploy-local.sh
kubectl --context kind-cloudlibrary -n library-dev get pods,svc,pvc,hpa
kubectl --context kind-cloudlibrary -n library-dev port-forward svc/frontend 8080:8080
```

Laisser le port-forward ouvert ; dans un autre terminal, lancer le test smoke. L'Ingress est un manifeste de départ : il nécessite un contrôleur et une configuration DNS/TLS. Le HPA exige metrics-server (à installer et vérifier). Les namespaces test/prod sont réservés mais sans déploiements. Pour arrêter le cluster, `kind delete cluster --name cloudlibrary` (efface ses données). Ne pas exécuter sur un cluster partagé.

Terraform, alternative au lancement direct du script : `terraform -chdir=infrastructure/terraform init` puis `terraform -chdir=infrastructure/terraform apply`. Ce code pilote le script local et décrit les ressources par référence aux manifests ; ce n'est pas une implémentation cloud native complète. `destroy` supprime le cluster et ses données.

## Avant GitHub

Vérifier `.gitignore`, ne jamais publier `.env`, les secrets, certificats ou états Terraform. Le workflow est fourni mais non exécuté ici ; le scan peut bloquer la publication jusqu'à correction des vulnérabilités. La phase de déploiement reconstruit les images dans un cluster CI éphémère ; elle ne déploie pas encore les artefacts GHCR sur une plateforme persistante.

Voir `docs/VALIDATION.md` pour les exigences restantes. Le projet n'est pas un rendu final certifié : les démonstrations, mesures et preuves sont à réaliser sur ta machine.
