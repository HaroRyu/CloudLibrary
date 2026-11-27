# CloudLibrary — Validation BC3

État des travaux au 27 novembre 2026. Cette grille distingue les résultats observés, les éléments implémentés et les validations encore nécessaires. Elle ne constitue pas une note ni une certification ISO.

## 1. Correspondance avec l'énoncé

| Domaine | Réalisations et preuves | Reste à confirmer |
|---|---|---|
| Architecture et conteneurisation | Frontend Nginx, FastAPI, PostgreSQL, Redis, Celery, MinIO ; images séparées ; smoke test Compose réussi dans GitHub Actions | Publication complète des images GHCR ; absence exhaustive de secrets en dur |
| Kubernetes | Deployments, Services, Ingress TLS, ConfigMaps, Secrets, PVC, requests/limits ; HPA observé de 1 à 3 répliques ; données conservées après redéploiement | Preuve spécifique de suppression/recréation de pod et comportement utilisateur pendant rolling update ; acceptation du stockage objet local |
| CI/CD et IaC | Workflow déclenché sur push ; lint, build et smoke test réussis lors de la première exécution ; Terraform apply et plan sans changement observés localement | Deuxième échec CI/CD à diagnostiquer ; trois scans, publication GHCR, déploiement des images publiées et reconstruction vierge à valider |
| Observabilité | Prometheus, Grafana, Loki, Alloy ; dashboards et logs accessibles ; alerte LibraryApiDown passée de FIRING à INACTIVE | Formalisation du périmètre et de la fenêtre SLI/SLO ; métrique P95 haute résolution à privilégier |
| Sécurité | TLS externe, JWT/Argon2, Secrets, RBAC vérifié, journalisation, sauvegarde/restauration, scan bloquant | Chiffrement interne et natif etcd non démontré ; preuve BitLocker à conserver ; séparation complète et IAM cloud non réalisés |
| FinOps | Optimisation des images et des réservations de ressources ; tests k6 avant/après ; estimation de coûts documentée | Vérifier les hypothèses et distinguer coûts estimés et réels ; mesures antérieures au dernier correctif frontend |
| Rapport | Documentation technique | Rapport final de 10 à 15 pages à rédiger |

## 2. SLI et SLO

Objectifs retenus pour le benchmark local sur `/api/health` :

- Latence P95 inférieure à 500 ms.
- Taux d'échec HTTP inférieur à 1 % (objectif de réussite supérieur à 99 %).

| Indicateur k6 | Avant | Après |
|---|---:|---:|
| Durée du scénario | 110 s | 110 s |
| Utilisateurs virtuels configurés au maximum | 30 | 30 |
| Requêtes | 29 188 | 27 587 |
| Débit | 265,30 req/s | 250,80 req/s |
| Latence moyenne | 55,73 ms | 58,97 ms |
| Latence P95 | 155,01 ms | 195,16 ms |
| Échecs HTTP | 0 % | 0 % |

Les deux benchmarks respectent les seuils. Le débit baisse et la latence augmente après optimisation ; il s'agit d'un arbitrage entre ressources réservées et performance. Ces mesures ne garantissent pas la disponibilité mensuelle ni les performances de toutes les routes métier. Le SLI `up` mesure la réussite de collecte Prometheus, pas directement la disponibilité perçue par l'utilisateur.

## 3. Résilience et persistance

- HPA : passage observé de 1 à 3 répliques backend pendant le test de charge.
- Redéploiement : pods applicatifs recréés et volumes persistants conservés ; catalogue de sept livres retrouvé.
- Alerte : indisponibilité simulée, passage à FIRING, puis retour à INACTIVE.
- Sauvegarde : dump PostgreSQL de 8 129 octets déposé dans MinIO, empreinte SHA256 vérifiée à la restauration.
- Restauration : base de test contenant sept livres, quatre emprunts et un utilisateur, avec comparaison des nombres de lignes ; base de test supprimée ensuite, base principale préservée.

La preuve spécifique d'une suppression de pod suivie de sa recréation, ainsi que la mesure des erreurs pendant un rolling update, restent à rassembler si elles n'ont pas déjà été conservées. Aucune tolérance à la perte d'un nœud n'est revendiquée.

## 4. Correspondance ISO/IEC 27001:2022

| Contrôle | Mesure | Limite |
|---|---|---|
| A.8.24 | HTTPS/TLS, certificat validé ; protection disque hôte BitLocker signalée | Pas de preuve de TLS interne généralisé ni de chiffrement etcd ; conserver preuve du disque effectivement protégé |
| A.5.15, A.8.2, A.8.3 | RBAC, accès aux logs autorisé pour Alloy et accès aux Secrets refusé lors des tests | IAM cloud absent ; permissions globales non auditées exhaustivement |
| A.8.5 | JWT, Argon2, authentification testée | Compte de démonstration |
| A.5.17, A.8.12 | Génération aléatoire des secrets, exclusion Git, Secrets Kubernetes | Pas de coffre-fort ni rotation automatisée démontrée |
| A.8.15 | Logs des connexions réussies et échouées dans Loki | Pas de dispositif d'audit complet revendiqué |
| A.8.16 | Grafana, Prometheus et alertes | Périmètre local |
| A.8.13 | Sauvegarde PostgreSQL vers MinIO et restauration testée | Pas de copie hors site démontrée |
| A.8.9 | Manifestes et Terraform versionnés | IaC locale pilotée par scripts |
| A.8.31 | Namespaces dev/test/prod | Test et prod réservés, isolation complète non démontrée |
| A.8.4 | Dépôt Git privé et token dédié | Revue de code non démontrée |
| A.8.25, A.8.28, A.8.7 | Lint, smoke test, scan Trivy bloquant ; correction libxml2 locale | Pipeline complet encore en échec |

## 5. FinOps

Voir `finops/finops-report.md` et les fichiers de mesures. Les optimisations concernent la taille des images et le dimensionnement des réservations Kubernetes. La baisse de réservation CPU n'implique pas automatiquement une baisse identique de la consommation réelle ou de la facture. Les mesures de ressources ponctuelles doivent être interprétées selon leur instant de collecte et le nombre de répliques.

## 6. CI/CD — anomalie ouverte

Le premier workflow a validé le job `validate` puis échoué sur `publish (frontend)` : six vulnérabilités HIGH de libxml2 2.13.9-r3. Le Dockerfile a été corrigé et la version 2.13.9-r5 ainsi que la syntaxe Nginx ont été vérifiées localement. Le deuxième workflow a échoué ; sa cause n'est pas encore confirmée.

Ne pas désactiver le scan de sécurité pour obtenir un pipeline vert. La validation finale devra démontrer la réussite des trois scans, la publication des images et le déploiement automatisé avec tests fonctionnels.

## 7. Limites et livrables restants

- MinIO local et Kind mono-nœud : confirmer l'acceptation de l'approche on-premise auprès de l'enseignant si nécessaire.
- Terraform orchestre les scripts et manifestes ; la reconstruction vierge n'est pas encore démontrée avec succès en CI.
- Conserver les preuves utiles : dashboard, alertes, logs d'authentification, TLS, HPA, restauration, mesures FinOps et GitHub Actions.
- Finaliser le rapport de 10 à 15 pages et préparer la démonstration.
