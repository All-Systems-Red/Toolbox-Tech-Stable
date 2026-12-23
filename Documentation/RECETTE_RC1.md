# Recette de promotion v2.2 RC1 vers v2.2 Stable

Date de préparation : 23 décembre 2026.

Objectif : figer le périmètre de support Windows 11 x64, sans gestion Entra ID, avec 26 actions en mode normal et cinq actions de recette distinctes. Les résultats d'une version antérieure ne prouvent pas la réussite de RC1.

## A. Compilation, intégrité, sécurité du lancement

- [ ] SHA-256 du ZIP confronté à une référence fiable ; extraction neuve, provenance approuvée par le SI.
- [ ] Compilation par Build-RC1.cmd, résultat [OK], dossier complet présent.
- [ ] Lancement standard, moteur prêt, pas d'élévation.
- [ ] Aucune rubrique [E] ni autre carte fictive « prochaine version ».
- [ ] En « Tous les outils » : 31 outils raccordés, 26 disponibles au lancement normal.
- [ ] Même résultat sur compte local et compte de domaine/Entra, avec cible=compte exécutant.
- [ ] Tentative de lancement en administrateur refusée ; ne pas affaiblir les politiques.
- [ ] Test-Source.ps1 réussi (AST/BOM/empreintes/JSON).
- [ ] Engine\Tests\Toolbox_Tech.Tests.ps1 : tous les tests réussis.
- [ ] Tests\Test-RC1.ps1 : tous les tests réussis, aucun contrôle inattendu en erreur.
- [ ] Refus de la stratégie temporaire : aucune action lancée.
- [ ] Dossier de publication copié sur un second poste Windows 11 x64 autorisé sans SDK .NET ; démarrage et diagnostic local validés.
- [ ] Examiner la provenance, la signature/le mécanisme d'approbation et les règles de diffusion avec le SI.

## B. Matrice fonctionnelle (mode normal)

Cocher seulement après un essai réel. Pour un équipement absent (batterie, Wi-Fi), un résultat SKIPPED/WARNING peut être correct ; valider sur un poste équipé si cette fonction doit être garantie. Un ERROR inexpliqué bloque la promotion. Un test de contrat n'est pas un test métier complet.

| Outil | Résultat attendu | Recette |
|---|---|---|
| Inventaire du poste | Modèle et ressources conformes | [ ] |
| Santé des disques | Volumes conformes ; disponibilité SMART explicite | [ ] |
| Rapport batterie | Refus sans écritures ; accord = rapport ou limitation expliquée | [ ] |
| Erreurs et événements critiques | Journaux lisibles, erreurs réelles expliquées | [ ] |
| Historique des incidents | Historique cohérent | [ ] |
| Services essentiels | États conformes aux services Windows | [ ] |
| Redémarrage en attente | État explicable | [ ] |
| Cartes réseau | IP/DNS locaux exacts | [ ] |
| Test TCP | Refus sans accord ; boucle locale ouverte/refusée distinguées | [ ] |
| État Wi-Fi | Interface active ou absence explicite | [ ] |
| Sécurité profil Wi-Fi | Authentification/chiffrement, jamais de clé | [ ] |
| Proxy/VPN | Configuration utilisateur, sans requête annuaire | [ ] |
| Simulation TEMP | Comptage seulement, aucun fichier supprimé | [ ] |
| Pilotes tiers | Inventaire disponible ou limitation explicite | [ ] |
| Périphériques en erreur | Codes PnP cohérents | [ ] |
| Imprimantes | Inventaire sans impression/purge | [ ] |
| Profils locaux | Lecture seule, aucune sélection d'autre cible | [ ] |
| Dossiers connus/OneDrive | Redirections signalées, pas de copie cloud | [ ] |
| Lecteurs réseau | Lecteurs persistants du compte cible | [ ] |
| Installation Office | Version/canal si accessible | [ ] |
| Diagnostic Outlook | Métadonnées uniquement | [ ] |
| Diagnostic Teams | État local sans nettoyage | [ ] |
| Audit rapide | Huit contrôles ; résultat global explicable et HTML | [ ] |
| Rapport HTML | Consentement, rapport de session minimal | [ ] |
| Rapport Markdown | Consentement, rapport de session minimal | [ ] |
| Synthèse technicien | Consentement, conseils et données minimales | [ ] |

Vérifier la recherche, la navigation clavier, le journal, Dernier résultat, la reconnexion, les erreurs locales, la fenêtre avec mise à l'échelle 100/125/150 %, l'absence de [E], et la fermeture du processus moteur. Les rapports minimaux ne doivent contenir ni secrets ni détails nominaux bruts. Ne pas diffuser les sorties détaillées.

## C. Recette facultative de sauvegarde (hors production)

D'abord vérifier en lancement normal (même compte local) que les cinq actions sont bloquées. Vérifier également le refus sur un compte de domaine/Entra, y compris si le lanceur de recette est utilisé. Sur un PC de test local autorisé, lancer Lancer-Recette.cmd : l'en-tête indique RECETTE LOCALE, les 31 actions deviennent disponibles. Utiliser uniquement des fichiers factices et deux dossiers privés locaux préexistants ; pas de fichiers de travail.

- [ ] Plan correct, Documents conservé, jonctions exclues individuellement.
- [ ] Simulation ne crée aucun dossier Backup.
- [ ] Refus explicites des destinations racine, UNC, ADS, traversal, système, profil, jonction, et chevauchements source/destination.
- [ ] Refus consentement initial, refus confirmation finale, mauvaise phrase : aucune copie.
- [ ] Copie factice avec phrase SAUVEGARDER : dossier neuf, manifeste, hash vérifiés ; WARNING partiel avec exclusions justifiées.
- [ ] Vérification : dossier Backup_<GUID> contenant le manifeste (pas le parent) ; aucune copie.
- [ ] Restauration dans dossier neuf, refus et double confirmation RESTAURER ; pas d'écrasement.
- [ ] Copie séparée de sauvegarde factice modifiée : intégrité refusée.
- [ ] Aucun changement des fichiers et jonctions d'origine ; aucune copie au-delà du périmètre confirmé.
- [ ] Test-RC1.ps1 -EnableBackupRecipe : tests de contrat OK ; aucune copie réelle par ce script.

Les tests non achevés de la recette sauvegarde interdisent de présenter les cinq actions comme « sauvegarde stable de production ». Elles restent hors périmètre de production, y compris après promotion du mode normal de la v2.2.

## D. Décision de diffusion

- Pour chaque action et test noter : conforme / WARNING justifié / FAIL / non testé.
- **GO :** compilation et tests réussis, 26 actions fonctionnelles dans leur périmètre, refus vérifiés, pas d'erreur inexpliquée, pas d'accès à des secrets ni de modification hors périmètre, paquet autonome éprouvé sur second poste, autorisation SI. La recette de sauvegarde demeure expérimentale.
- **NO GO :** échec de sécurité, défaut d'intégrité, erreur non expliquée, lancement possible en élévation, sauvegarde accessible en mode normal, export non autorisé ou absence de test essentiel.
- Enregistrer la version, le SHA-256 de la publication, la date et les preuves locales ; ne pas publier de données utilisateur avec les résultats.
- La version est alors renommable en v2.2 Stable après décision de recette ; ne pas modifier simplement le nom affiché sans validation du paquet final.
