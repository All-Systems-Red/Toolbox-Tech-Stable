# Recette PC Windows 11 — Toolbox Tech v2.2 Portable Preview 3

Date de préparation : 23 décembre 2026. Version candidate, non homologuée.
Préserver la Preview 2 et travailler sur une extraction neuve.

## 1. Démarrage (environ 10 min)

- [ ] PC de recette autorisé, session standard ; SDK .NET 10 x64 installé.
- [ ] Vérifier le SHA-256 de l'archive avec la valeur fournie séparément.
- [ ] Exécuter Build-Preview.cmd. Résultat attendu : publication réussie, code 0.
- [ ] Lancer Lancer-Toolbox.cmd, moteur prêt, compte cible = compte exécutant.
- [ ] Entra ID grisé, aucune action possible.
- [ ] Catalogue : 31 raccordés ; 26 disponibles côté Entra/domaine et 31 côté compte local reconnu.
- [ ] Aucun changement persistant de stratégie d'exécution ou élévation.
- [ ] Les 21 outils de Preview 2 restent accessibles comme avant (voir RECETTE_PREVIEW2.md).

Si le moteur est refusé : relever les erreurs locales ; respecter les stratégies du SI. Ne pas employer Bypass ou désactiver les protections.

## 2. Cinq nouveaux diagnostics / exports (15–20 min)

| Test | Attendu |
|---|---|
| Matériel > Rapport batterie : refuser | CANCELLED, aucun rapport batterie généré |
| Matériel > Rapport batterie : accepter | Rapport local ou WARNING/SKIPPED explicite selon matériel et droits |
| Réseau > Proxy et VPN | Lecture des paramètres du compte, aucun appel Entra |
| Maintenance > Nettoyage TEMP : simulation | Nombre de fichiers directs ; aucune suppression |
| Microsoft 365 > Diagnostic Outlook | Métadonnées uniquement, pas de contenu de message ni de réparation |
| Rapports > Audit global rapide | Confirmation, huit contrôles et rapport HTML minimal. WARNING possible selon le poste |

Vérifier « Dernier résultat », délais, statut et journal. Comparer les résultats AUX FAITS du poste. Le succès de la GUI ne garantit pas celui de l'action.

## 3. Sauvegarde/restauration (25–35 min, PC local de test uniquement)

Utiliser le compte de recette local standard avec quelques fichiers factices dont des noms contenant espaces et accents. Fermer les applications qui pourraient écrire dans ces dossiers. Créer manuellement deux répertoires privés existants sur le lecteur de recette, par exemple D:\Sauvegardes et D:\Restaurations. Vérifier qu'ils sont hors profil Windows et ne contiennent pas de données réelles. Ne pas utiliser de dossier de production. La limite de contrôle est 256 Mio et 2 000 fichiers.

- [ ] Plan : vérifier la présence de Documents et l'exclusion des jonctions de compatibilité Windows.
- [ ] Simulation : destination autorisée ; aucun dossier Backup créé.
- [ ] Simulation : refus explicite d'une racine (D:\), UNC, système, dossier du profil, jonction, chemin ambigu ; ne jamais tester une écriture réelle vers ces chemins.
- [ ] Copie : refuser l'accord de recette ; aucun dossier créé.
- [ ] Copie : accepter l'accord de recette, refuser la confirmation finale ; aucun dossier créé.
- [ ] Copie : accepter, saisir la phrase en minuscules ; le bouton final reste inactif ; annuler.
- [ ] Copie : accepter et taper exactement SAUVEGARDER. Vérifier le dossier Backup_<GUID>, le manifeste et les fichiers. WARNING BACKUP_PARTIAL attendu si exclusions.
- [ ] Vérification : sélectionner le dossier Backup_<GUID> contenant directement backup_manifest.json, puis la racine de restauration. Attendu : intégrité validée, aucun dossier Restore créé.
- [ ] Restauration : refuser, aucune copie.
- [ ] Restauration : confirmer, taper RESTAURER. Attendu : dossier Restore_<GUID> neuf, contenu factice conforme ; aucune écriture dans les sources.
- [ ] Dans une **copie séparée de la sauvegarde factice** nommée Backup_<nouveau GUID de 32 hex>, modifier un fichier factice identifié ; vérifier que la simulation refuse l'intégrité.
- [ ] Vérifier que les fichiers et jonctions d'origine sont inchangés.
- [ ] En compte Entra/domaine, vérifier les cinq boutons de sauvegarde inactifs ; ne pas tenter de les contourner.

Une sauvegarde partielle n'est pas une sauvegarde intégrale. Le manifeste vérifie les fichiers répertoriés, pas l'identité du créateur. Pas de VSS, ACL ni ADS ; pas de restauration dans un profil existant. Les limites sont des contrôles de recette, pas des quotas contre les mutations concurrentes. L'outil ne nettoie pas automatiquement les données de recette : examiner les dossiers avant suppression manuelle.

## 4. Tests de contrat (10 min)

Depuis le dossier source extrait et vérifié, dans Windows PowerShell 5.1 standard, si autorisé par les stratégies en vigueur :

```powershell
powershell.exe -NoProfile -File .\Tests\Test-Preview.ps1
```

Le test exerce des diagnostics, le refus de l'export batterie, les entrées invalides, les actions interdites et un export HTML local. Il ne lance aucune copie/restauration réelle. Il requiert une stratégie d'exécution compatible avec les scripts vérifiés ; sinon, marquer cette étape bloquée, sans contourner la politique du SI.

## 5. Décision

Noter pour chaque action : OK attendu / WARNING justifié / FAIL / non testé. Conserver les rapports locaux, sans les diffuser tels quels. La validation de Preview 3 requiert la réussite de la compilation, les tests de contrat, les essais fonctionnels et les tests de refus. Toute erreur inexpliquée ou écritures hors périmètre bloque la diffusion. Le PC de recette n'est pas équivalent à une homologation de production.
