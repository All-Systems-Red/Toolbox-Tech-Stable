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

# Guide utilisateur — Toolbox Tech v2.1 RC3

| Menu | Fonctionnalités et restrictions |
|---|---|
| 1 Matériel | CPU/RAM, BIOS, disques/compteurs, batterie HTML et synthèse locale. Valeurs absentes = limites du fournisseur; vérifier les résultats OEM. |
| 2 Diagnostic | Événements échantillonnés (métadonnées), crash, services, reboot en attente, synthèse JSON. Pas de lecture/export du corps des événements. |
| 3 Réseau | Interfaces, tests externes avec consentement, TCP, Wi-Fi sans clé, proxy/VPN/Entra, flush DNS avec confirmation. Diagnostic de session VPN/PRT seulement dans la session standard ciblée. |
| 4 Maintenance | SFC, DISM, CHKDSK en ligne, création de point système (admin); TEMP direct de l'utilisateur standard seulement. Reset WU suspendu. |
| 5 Pilotes | Inventaire PnP, erreurs périphériques, export dans Reports en mode élevé. Installation INF suspendue. |
| 6 Imprimantes | Inventaire, files, export, page de test locale avec consentement. Purge globale suspendue. |
| 7 Profils | Inventaire, cible explicite, dossiers connus et OneDrive, lecteurs persistants. cmdkey limité au compte cible standard; aucune suppression d'identifiant. |
| 8 M365 | Inventaire Office et Outlook/Teams; caches Teams renommés, pas effacés. Réparation Office manuelle via Paramètres. |
| 9 Sauvegarde | Plan sans écriture, copie Robocopy avec vérifications SHA-256, restauration dans un nouveau dossier. |
| R Rapports | Audit rapide (pas de requête Internet automatique), HTML, MD, ZIP minimal vérifié, emplacement des fichiers, instructions de conservation. |
| P | Affichage configuration effective. |
| E | Instructions administrateur; pas de relance automatique. |

## Sauvegarde et restauration

Depuis la session standard du compte assisté, fermer les applications, lancer le plan et lire les exclusions. La Toolbox n'est pas une solution de sauvegarde complète : pas de VSS, image système, état des applications, fichiers cloud-only ou données hors des dossiers locaux éligibles. Les ACL d'origine ne sont pas restaurées; seule l'intégrité du flux principal est vérifiée (pas les flux alternatifs, les ACL et les métadonnées avancées ni l'intégralité des dossiers vides). La vérification utilise plusieurs lectures de chaque fichier, ce qui peut être long. Le manifeste ne prouve pas l'authenticité ni la provenance.

Choisir une destination locale hors profils et répertoires protégés, ex. `E:\Sauvegardes`. Une racine `E:\` sera transformée en dossier dédié. Les chemins relatifs, raccourcis 8.3, jonctions, UNC, ADS, points de réanalyse et chemins ambigus sont refusés. Les points de réanalyse internes à une source éligible sont exclus individuellement et inscrits au manifeste (sans suivre ni recréer le lien). Un point de réanalyse dans la racine/les parents, un fichier chiffré EFS ou hors ligne/à rappeler, ou un accès refusé entraîne l'exclusion du dossier concerné. Les restaurations refusent tous les points de réanalyse. Les contrôles ne sont pas atomiques ; ne pas modifier les chemins pendant la copie. Une sauvegarde partielle n'est pas une sauvegarde intégrale du profil. Ne jamais utiliser un dossier incomplet sans manifeste vérifié. Le manifeste créé n'est pas signé.

La restauration exige un manifeste v2.1 vérifié. Elle contrôle l'ensemble de fichiers avant et après copie; crée un dossier Restore_<GUID> et ne fusionne pas directement dans le profil. Comparez les données, puis faites la remise en place manuellement. Un échec laisse les copies partielles en place, sans suppression automatique.

## Teams
Fermer Teams entièrement. La maintenance renomme quelques caches ciblés en suffixe .bak_GUID; elle ne supprime pas le profil et ne garantit pas la résolution d'un incident. Pour revenir en arrière, quitter Teams, préserver le nouveau cache, puis renommer manuellement le cache .bak vers son nom initial. Aucun lancement forcé.

## Statuts
OK : action terminée au sens du contrôle effectué, pas une certification du système.
WARNING : résultat partiel, incertain ou anomalies détectées.
ERROR : échec ou résultat non validé.
SKIPPED : non exécuté (contexte, indisponibilité, action suspendue).
CANCELLED : confirmation absente ou refusée.

## RC2 — lecture des rapports
R → 7 produit un HTML technicien distinct, avec conseils génériques. R → 4 n’inclut pas ce fichier ni les inventaires détaillés. L’affichage local est borné. Les codes de motif sont issus d’un catalogue fermé, non des messages natifs.
