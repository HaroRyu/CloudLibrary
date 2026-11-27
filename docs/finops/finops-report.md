# Bilan FinOps — CloudLibrary

## 1. Objectif

La démarche FinOps vise à optimiser l'utilisation des ressources informatiques de CloudLibrary tout en maintenant un niveau de performance satisfaisant.

## 2. Optimisation des images Docker

La séparation des dépendances Python du backend et du worker a permis de réduire la taille cumulée affichée des images Docker de 808 MB à 735 MB, soit une réduction de 9 %.

Les nouvelles images ont été déployées dans Kubernetes sans erreur de démarrage constatée.

## 3. Optimisation des ressources Kubernetes

Les réservations CPU ont été ajustées en fonction des besoins observés. Avec une seule réplique backend, elles passent de 300m à 155m, soit une réduction de 48,3 %.

Les réservations mémoire passent de 384 Mi à 432 Mi afin de corriger le sous-dimensionnement initial de certains composants.

## 4. Validation des performances

Deux benchmarks k6 ont été réalisés sur l'endpoint de santé de l'application, avec un scénario de 110 secondes et jusqu'à 30 utilisateurs virtuels.

| Indicateur | Avant | Après |
|---|---:|---:|
| Requêtes HTTP | 29 188 | 27 587 |
| Latence moyenne | 55,73 ms | 58,97 ms |
| Latence P95 | 155,01 ms | 195,16 ms |
| Débit HTTP | 265,30 req/s | 250,80 req/s |
| Taux d'échec | 0 % | 0 % |

Les seuils définis sont respectés dans les deux configurations : latence P95 inférieure à 500 ms et taux d'échec inférieur à 1 %. Le mécanisme HPA reste opérationnel.

## 5. Estimation financière

L'infrastructure locale ne nécessite aucun abonnement cloud. En supposant une consommation électrique moyenne de 60 W, une utilisation de huit heures par jour et un tarif de 0,2001 €/kWh, le coût électrique mensuel est estimé à 2,88 €.

Un hébergement cloud mononœud disposant de 4 vCPU, 8 Go de RAM et 80 Go de stockage est estimé à environ 12,50 € HT par mois, soit 150 € HT par an, avec une provision pour les sauvegardes et le nom de domaine.

## 6. Limites

Les tests concernent uniquement l'endpoint de santé. Les résultats peuvent varier selon les ressources disponibles sur la machine hôte.

Une seule exécution complète par configuration a été retenue. La variation des performances ne peut donc pas être attribuée avec certitude au seul redimensionnement.

La réduction des réservations CPU ne correspond pas nécessairement à une économie financière directe. Les coûts présentés restent des estimations et non des dépenses réellement facturées.

## 7. Conclusion

Les optimisations réalisées ont permis de réduire la taille des images Docker et d'améliorer le dimensionnement des ressources Kubernetes. Malgré une augmentation de certaines latences, les seuils de performance restent respectés et aucune erreur HTTP n'a été observée durant les benchmarks.