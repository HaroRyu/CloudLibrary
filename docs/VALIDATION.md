# Validation BC3 — checklist de travail

| Domaine | Fourni | À vérifier / compléter |
|---|---|---|
| Application et Docker (20) | API, interface, worker, Compose, images, smoke test | Build, test fonctionnel, tailles d'images, persistance |
| Kubernetes (20) | Deployments, Services, PVC, Secrets, ConfigMap, HPA, Ingress | Installer ingress et metrics-server, TLS, test de charge, suppression de pod, rolling update, preuve HPA |
| CI/CD et IaC (20) | Workflow GitHub, Terraform local avec script Kind | Exécuter CI, corriger scans, publier, déployer les images publiées, valider approche IaC locale avec enseignant |
| Observabilité (10) | Prometheus, Grafana, alerte API, logs stdout | Tester alerte, centraliser logs (Loki), installer supervision dans K8s, mesurer SLI |
| Sécurité (10) | Argon2, JWT expirant, SQL paramétré, secrets générés, conteneurs Python non-root, événements de connexion | TLS, chiffrement au repos, RBAC/IAM et permissions S3 minimales, backup et restauration, séparation réelle dev/test/prod, politiques réseau et revue Git |
| FinOps (10) | Script de charge, limites de ressources, monitoring optionnel | Mesurer baseline et deux optimisations, calculer coûts avec hypothèses et tarifs réellement vérifiés |
| Rapport (10) | README et cette checklist | Rapport personnel 10–15 pages avec preuves et arbitrages |

## SLI/SLO proposés (objectifs, pas résultats)
- Disponibilité API >= 99 % sur une période de test définie, mesurée par sondes HTTP ; le scrape Prometheus seul ne suffit pas à prouver la disponibilité utilisateur.
- Latence p95 < 500 ms sur une charge définie. Exclure /metrics et documenter le type de requêtes.
- `k6 run scripts/load.js` : charge synthétique sur /health, à compléter par une charge métier authentifiée pour une mesure représentative.

## Tests de résilience
- Relever `kubectl --context kind-cloudlibrary -n library-dev get pods`.
- Supprimer un pod backend et vérifier sa recréation.
- Lancer un rolling restart backend et suivre le rollout. Mesurer les erreurs utilisateur pendant le remplacement.
- Après installation de metrics-server, observer le HPA sous charge. Ne pas inventer les résultats.

## ISO 27001 (correspondances demandées dans le sujet)
A.8.5 authentification : Argon2/JWT ; A.5.17 et A.8.12 secrets : génération locale et exclusion Git (Secret K8s non chiffré par défaut) ; A.8.15 logs : événements connexion ; A.8.16 surveillance : métriques/alerte ; A.8.9 configuration : manifests versionnables. À compléter : A.8.24 chiffrement, A.5.15/A.8.2/A.8.3 contrôle d'accès, A.8.13 sauvegardes, A.8.31 séparation, A.8.4 accès source, A.8.25/A.8.28/A.8.7 sécurité CI. Aucune revendication de conformité ISO.

## FinOps
1. Mesurer `docker stats --no-stream` et temps de build, taille d'images, consommation mémoire au repos et sous charge.
2. Comparer avant/après réduction de la concurrence Celery et ajustement des requests/limits. Mesurer débit et latence pour vérifier l'absence de dégradation excessive.
3. Coût local = consommation électrique mesurée (kWh) × prix réel du kWh. Une estimation cloud distincte nécessite des tarifs et une configuration vérifiés. Ne pas présenter 0 € d'abonnement comme 0 € de coût total.

## Limites
Aucun fournisseur cloud sélectionné : MinIO local ne constitue pas un service objet cloud externe ; IAM cloud absent. Valider cette dérogation auprès du professeur. L'application locale n'est pas conçue pour être exposée sur Internet. Aucun test d'exécution Docker/Kubernetes/Terraform n'a pu être réalisé dans l'environnement de création du ZIP.
