# Toolbox Tech v2.1 — RC4a (correctif ACL, 22/12/2026)

**Candidate de recette uniquement.** Windows 11 / Windows PowerShell 5.1.

## Incident RC4 et correction
- RC4 : 15 AST/BOM et JSON conformes sur le PC local ; 71 PASS / 2 FAIL. Les deux tests autorisant la lecture seule ont échoué. Les 4 tests négatifs ACL ne pouvaient pas être considérés comme probants puisqu'ils acceptaient n'importe quelle exception.
- Diagnostic confirmé sur le PC local : conversion de 0x500D0156 vers l'énumération FileSystemRights refusée ; intersection de 0x001200A9 et 0x500D0156 égale à zéro.
- RC4a : masque et droits évalués en Int32 avec test explicite non nul, en conservant exactement le masque de sécurité RC4. Lecture native des SID, propriétaire administratif, DACL non nulle, contrôle des points de réanalyse et contrôles avant chargement inchangés.
- Assertions renforcées : les quatre refus ACL doivent produire le message exact de la garde. Toute autre exception entraîne FAIL. Le cas AppContainer lecture seule vérifie aussi le masque générique lecture + exécution observé sur le poste.
- Aucun droit NTFS ni stratégie Windows modifié par ce correctif. Aucune opération suspendue réactivée.
- 73 assertions attendues (dont 7 assertions ACL, la première couvre deux cas). **Non exécutées en Windows à ce stade.** PSScriptAnalyzer absent du poste.

## Recette
1. Télécharger RC4a, vérifier le SHA-256 publié, extraire dans un dossier neuf nommé Toolbox_Tech_v2.1_RC4a. Ne pas fusionner avec RC4 ou RC3.
2. En session standard, appliquer uniquement les règles d'exécution déjà autorisées ; si l'archive vérifiée est marquée comme téléchargée, suivre la procédure de recette approuvée par le SI. Lancer les deux scripts de Tests. Attendre 15 AST/BOM conformes, JSON valide, 73 PASS / 0 FAIL.
3. Ne rien installer en mode élevé avant réussite des tests. Conserver intacte l'installation RC3 existante dans Program Files. Une installation RC4a contrôlée sera ensuite nécessaire pour tester le lancement ADMIN ELEVE.
4. Si un test échoue, transmettre sa sortie exacte (les exceptions ACL inattendues sont désormais affichées). Ne pas contourner les permissions ni la signature.

## Historique RC4 — correctifs conservés

# Toolbox Tech v2.1 — RC4 corrective (22/12/2026)

**Candidate de recette uniquement.** RC3 : 61 assertions réussies sur Windows PowerShell 5.1, sauvegarde/restauration et refus d'altération validés sur le PC de recette. Blocage administrateur confirmé à la ligne 36 (IdentityNotMappedException) malgré une installation protégée. RC4 : 71 PASS / 2 FAIL constatés sur Windows ; RC4a à valider. PSScriptAnalyzer absent du poste lors de la recette précédente.

| Référence | Correctif |
|---|---|
| RC3-01 | Affichage explicite des booléens avant inspection des propriétés. |
| RC3-02 | Refus explicite d'une cible différente en session standard (y compris paramètre de démarrage). |
| RC3-03 | Correction ciblée des espaces insécables mal décodés dans les lignes de sécurité Wi-Fi, sans modifier les noms de profil/SSID. Pas de garantie pour tous les encodages OEM. |
| RC3-04 | Message indiquant de sélectionner le dossier Backup_GUID contenant directement le manifeste ; aucune sélection automatique. |
| RC3-05 | Conseil de lancement élevé autorisé si powercfg échoue en standard ; pas d'élévation automatique ni de promesse de rapport. |
| RC3-06 | Autonomie nulle si la valeur est indisponible/hors plage, dont 71582788 minutes observées. |
| RC3-07 | Alias stable par SID dans une même session, association conservée uniquement en mémoire. |
| RC3-08 | ACL lues directement en SID, contrôle du propriétaire, refus DACL nulle, droits d'écriture (y compris génériques) non autorisés, garde avant tout chargement des modules. |

Aucun assouplissement de l'UAC, de la stratégie d'exécution ou des ACL existantes. Aucune action suspendue dans RC3 n'est réactivée. Les rapports et sauvegardes gardent leur schéma v2.1. Windows 11 / Windows PowerShell 5.1 natif 64 bits : priorité de recette ; Windows 10 non validé pour ce lot.

## Historique (avant correctif RC4)

# RC3

- Exclusion individuelle des points de réanalyse internes aux sources éligibles ; ne plus écarter systématiquement tout Documents pour une jonction.
- Garde-fous et comparaison des fichiers/exclusions, manifeste enrichi et avertissement de restauration partielle.
- Motif fermé BACKUP_PARTIAL (rapports pseudonymisés) ; bandeau RC3.
- 9 nouvelles assertions à valider sur Windows. Aucun changement de politique d'exécution ou d'élévation.

# Changelog

## 2.1 RC2a — correctif de recette

- Retour poste physique : 50 PASS / 2 FAIL, uniquement assertions HTML. AST et BOM acceptés pour les scripts examinés, avec doublons dus à une extraction trop large.
- Décodage HTML uniquement dans les assertions, vérification des cellules et recherche de secret dans les deux représentations.
- Vérification AST ciblée sur les quinze scripts canon.
- Application, configuration, lanceur et douze modules strictement inchangés (bandeau RC2). Suite corrigée : résultat Windows à confirmer.

## 2.1 RC2 — 2026-12-22

- Base RC1 vérifiée par empreintes; validation utilisateur RC1 : 15 scripts AST/BOM, JSON, 30 PASS / 0 FAIL, test TCP local ouvert et fermé.
- Lanceur : consentement ponctuel RemoteSigned uniquement en compte standard, cinq scopes Undefined et Restricted effective. Aucune modification persistante, pas de déblocage automatique.
- Hôte console détecté explicitement; ISE non pris en charge.
- Motifs TCP stables et classification d’événements, redémarrage, limites OneDrive; messages locaux structurés.
- Journal minimal : code de motif fermé; rapports pseudonymisés avec motif, résumé de session et synthèse technicien locale.
- 22 assertions supplémentaires; 52 au total à exécuter en PS 5.1. Les quatre opérations suspendues restent suspendues.

## 2.1 RC1 — 2026-12-22
Version de correction conservatrice issue de Toolbox Tech v2.0 Complete.

- Lancement natif PS 5.1, aucune option Bypass, aucun %*.
- Configuration bornée en lecture seule depuis l'outil; garde-fous non désactivables par JSON.
- Retrait de l'auto-élévation depuis chemins portables; installation administrative contrôlée.
- Sessions uniques, ACL dédiées, journalisation par métadonnées, suppression automatique retirée.
- Contrat résultat plus strict, erreurs d'écriture visibles, invalidité JSONL bloquante.
- Protection des chemins et recouvrement source/destination, refus de liens/reparse observés; arguments variables quotés.
- Wi-Fi : aucun appel de révélation; diagnostics utilisateur limités au contexte correct.
- Sauvegarde recodée : plan non-mutant, GUID, Robocopy additif, contrôle du flux principal SHA256; restauration dans dossier neuf, vérification manifeste.
- TEMP limité aux fichiers directs de la session standard, double confirmation; caches Teams renommés; opérations Windows Update/spooler/installation pilote/réparation Office suspendues.
- ZIP de session minimal avec contrôle de contenu et hashes; rapports détaillés sur confirmation.
- Tests Windows autonomes élargis et rapport de vérification locale.
- Limites résiduelles et contraintes de sécurité décrites dans les guides. Aucun test exécuté sur Windows par l'auteur de cette version.
