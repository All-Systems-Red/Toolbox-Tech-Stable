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

## Ordre de recette RC4
1. Télécharger l'archive et comparer son SHA-256 à l'empreinte publiée avec le livrable, puis extraire dans un nouveau dossier local. Ne pas mélanger les versions.
2. En session standard, depuis ce dossier, lancer les deux scripts de Tests avec la politique déjà autorisée. 15 AST/BOM + JSON et 73 PASS / 0 FAIL attendus.
3. Vérifier le refus de lancement élevé en mode portable. Conserver l'installation RC3 et ses rapports, sans écrasement.
4. Si les tests réussissent, faire installer RC4 depuis l'archive vérifiée dans un nouveau dossier protégé prévu à %ProgramFiles%\ToolboxTech selon le guide. L'ancien dossier doit être archivé séparément, sans perdre les journaux.
5. Contrôler le bandeau ADMIN ELEVE, au moins une opération en lecture seule et la cible du bandeau. Si un refus subsiste, ne pas contourner.
6. Rejouer les anomalies du tableau et la recette élevée. À ce stade, aucune homologation production.

## Historique RC3 (conservé pour la traçabilité)

# Toolbox Tech v2.1 — RC3 (correction sauvegarde)

**Version de recette, NON homologuée pour la production.** La RC2a a passé 52/52 assertions et les 15 contrôles AST/BOM sur le poste physique. RC3 : 61 assertions validées en Windows, recette élevée bloquée.

## Démarrage (session standard)
1. Extraire entièrement l'archive RC4a dans un dossier local **dédié et neuf**, sans fusion avec RC1/RC2/RC3/RC4 et sans extraction directe dans Downloads. Le dossier racine de l'archive s'appelle Toolbox_Tech_v2.1_RC4a. Le bandeau doit afficher RC4a.
2. Comparer les empreintes des fichiers avec `SHA256SUMS.txt` avant tout lancement. Elles vérifient l'intégrité, **pas** l'authenticité de l'éditeur.
3. Double-cliquer sur `Toolbox_Tech.bat`. Le lanceur utilise Windows PowerShell natif. Si les cinq portées sont Undefined, que la politique effective est Restricted et que le compte est standard, il propose explicitement un lancement ponctuel RemoteSigned (O/N, défaut N). Aucun changement persistant, aucune désactivation de GPO, aucun déblocage de fichier. Toute stratégie explicite est respectée. En cas de blocage, consulter le SI pour une signature et une distribution autorisées. Ne pas assouplir GPO, AppLocker, WDAC ou la stratégie d'exécution.
4. Utiliser les menus 1–9, R, P, 0. Le mode E indique la procédure administrateur (pas d'élévation automatique).
5. Dans R → 7, générer une synthèse technicien locale avec motifs et conseils génériques. Les rapports détaillés restent locaux; les exports HTML/MD/ZIP de session sont minimaux et ne sont pas chiffrés.

## Correctif RC3
- La jonction de compatibilité `Documents\Ma musique` vers `Music`, confirmée sur le poste de test, ne doit plus exclure Documents entier.
- Inventaire des sources : exclusion individuelle des points de réanalyse, jamais de parcours de la cible. Les attributs hors ligne, rappel ou chiffrement restent bloquants pour le dossier concerné. Le point de réanalyse d'une racine ou d'un parent reste bloquant.
- Robocopy exclut explicitement les chemins détectés (`/XD`, `/XF`, avec `/XJ` et `/SL` maintenus). Les destinations et restaurations refusent toujours les points de réanalyse. Comparaison SHA-256 des fichiers et vérification de la stabilité de la liste des exclusions. Manifeste enrichi, schéma 2.1 conservé. WARNING/BACKUP_PARTIAL en cas d'exclusion, y compris à la simulation de restauration.
- Limites : sans instantané, le parcours et la copie ne sont pas atomiques. Fermer les applications et ne pas modifier les fichiers ou les chemins pendant l'opération. Les exclusions ne sont pas restaurées ; le manifeste n'est pas signé. Aucun assouplissement des droits.
- 9 assertions de recette supplémentaires (61 PASS attendus, si aucune erreur). Le test crée une jonction et copie uniquement un jeu de données factices dans un dossier LocalAppData dédié. Windows PowerShell 5.1 et NTFS requis ; aucun test sur profil réel.

## Nouveautés RC2
- Détection et message explicite pour les hôtes non pris en charge : ISE, console redirigée, non interactive. ISE reste hors périmètre.
- TCP : code de motif stable, distinction refus / timeout / DNS / réseau inaccessible / erreur interne, IPv4 et IPv6 littérales. Noms DNS : connexion IPv4 dans cette RC. Le délai contrôle l'attente de la connexion; la résolution DNS et le nettoyage peuvent prolonger la durée totale.
- Affichage local lisible et borné, sans JSON brut par défaut.
- Rapports minimal HTML/Markdown/ZIP enrichis de motifs fermés, synthèse technicien HTML séparée, aucune copie automatique des inventaires détaillés.

## Pour la recette
Dans Windows PowerShell **5.1** standard, depuis le dossier extrait (et après autorisation de la politique d'exécution) :
```powershell
.\Tests\Verify-StaticSyntax.ps1
.\Tests\Toolbox_Tech.Tests.ps1
.\Toolbox_Tech.ps1 -NoMenu
```
Chaque test est lancé dans un processus PowerShell séparé ou une console dédiée : les deux scripts de tests utilisent `exit`.
Consulter `Documentation/Guide_Depannage_et_Recette.md` pour les contrôles complémentaires sur poste de test dédié (ou VM).

## Conservation des données
- Session standard : `%LOCALAPPDATA%\ToolboxTech\Session_<GUID>\Logs` et `Reports`.
- Session élevée : sous le dossier administrateur installé (voir guide).
- Les ACL de la session sont créées explicitement (compte exécutant standard, SYSTEM et administrateurs ; en mode élevé SYSTEM et administrateurs).
- Les exports détaillés peuvent contenir des informations personnelles, matérielles, chemins internes et identifiants. Contrôler leur contenu avant toute diffusion.
- Aucune conservation automatique destructrice. Les paramètres RetentionDays et MaxLogFiles sont indicatifs pour l'administration manuelle.
- Sauvegardes sur un support local dédié et protégé (ex. disque externe chiffré selon la politique du SI); pas de sauvegarde sur partage UNC ni dans le profil ou répertoires système.

## Décisions de sécurité
Les actions de reset Windows Update, purge globale du spooler, installation de pilote et réparation Office automatique sont suspendues. Elles renvoient SKIPPED sans modification. Les clés Wi-Fi ne sont jamais demandées en clair. Voir CHANGELOG et matrice des corrections.

Voir `Documentation/README.md`, `Documentation/Architecture_et_Contrats.md`, `Documentation/Guide_Depannage_et_Recette.md`, `Documentation/RAPPORT_TESTS.md`.
