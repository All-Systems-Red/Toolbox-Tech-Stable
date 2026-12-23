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

# Recette spécifique RC3 — poste physique local

1. Extraire entièrement dans un dossier neuf, vérifier les empreintes, utiliser Windows PowerShell 5.1 non élevé sous un compte de test contenant uniquement des données factices. Ne pas modifier une stratégie d'entreprise.
2. Exécuter `powershell.exe -NoProfile -File .\Tests\Verify-StaticSyntax.ps1` et `powershell.exe -NoProfile -File .\Tests\Toolbox_Tech.Tests.ps1` depuis la racine. Attendre 15 AST/BOM conformes et 73 PASS / 0 FAIL. PSScriptAnalyzer reste à effectuer si absent. Ne pas lancer les opérations réelles si un test échoue.
3. Ajouter un fichier factice dans Documents et vérifier 9 → 1 : Documents éligible, `Ma musique` exclu uniquement si présent, motif BACKUP_PARTIAL. Aucun besoin de supprimer la jonction Windows.
4. 9 → 2 vers `D:\Sauvegardes` si support local autorisé et libre. Aucun dossier Backup_ créé. Vérifier 6 sources si les six sont présentes, locales et éligibles. Un WARNING est normal si les exclusions sont explicites.
5. Seulement après validation des étapes précédentes, tester 9 → 3 avec les seuls fichiers factices et les confirmations. Vérifier le manifeste local `backup_manifest.json` : Documents/Files présent, Documents/Exclusions comporte la jonction, Verified=true et Partial=true. Aucun lien copié. Vérifier un fichier Documents dans le dossier de sauvegarde.
6. 9 → 4, puis 9 → 5 après validation, vers `D:\Restaurations` (distinct de la sauvegarde et des sources). Contrôler SHA-256 des fichiers restaurés ; aucun lien recréé ; aucune modification des fichiers originaux. WARNING attendu si sauvegarde partielle.

Les étapes 5-6 ne sont pas encore validées en Windows par l'auteur. La RC4 n'est pas homologuée pour la production. La suite historique ci-dessous reste applicable aux autres modules.

# Recette Windows — obligatoire avant usage en production

## 1. Environnement
- VM Windows 10 et 11 représentatives du parc (FR et EN), snapshots de retour arrière.
- Compte utilisateur standard, administrateur distinct, compte joint AD/Entra si disponible.
- Windows PowerShell 5.1 Desktop natif; vérifier `$PSVersionTable`. Ne pas utiliser pwsh.
- Clé USB de test / disque secondaire jetable avec fichiers factices et témoins SHA256.
- Aucune donnée réelle d'agent, aucun secret réel dans les tests.

## 2. Modes d'installation

**Portable standard** : dossier local extrait, nommé par exemple `C:\Users\Technicien\Downloads\Outils d'admin été !\Toolbox_Tech_v2.1`. Exécuter le BAT normalement. Si aucune stratégie explicite et Restricted effective en compte standard, le BAT propose RemoteSigned pour le processus enfant seulement, avec refus par défaut. Demander l’accord du SI avant de l’accepter. Ne pas débloquer automatiquement les fichiers téléchargés. Les sorties ne sont pas dans l'archive.

**Administrateur (après validation du SI seulement)** : copier les fichiers vérifiés dans un nouveau dossier `%ProgramFiles%\ToolboxTech` avec un compte habilité et une procédure de distribution maîtrisée. Vérifier propriétaire SYSTEM, Administrateurs ou TrustedInstaller et ACL sans écriture/suppression/changement de droits des utilisateurs ordinaires, sur le dossier, Config, Modules, le BAT et tous scripts/fichiers. Ne pas réutiliser un dossier préexistant contrôlé par un utilisateur. Vérifier aussi les répertoires parents, pas de jonction. Le contrôle intégré est conservateur et peut refuser des ACL personnalisées : ne pas désactiver ce contrôle. Si politique AllSigned, faire signer par un éditeur approuvé. Utiliser « Exécuter en tant qu'administrateur » uniquement sur le lanceur vérifié **déjà installé**. Le script ne sollicite pas d'UAC depuis un dossier portable. Si un SID est ambigu : relancer le script depuis la console administrateur autorisée avec `-TargetUserSid 'S-1-...'` (SID réel choisi après inventaire). Vérifier que le bandeau correspond au compte cible.

## 3. Tests unitaires & AST
Depuis la session standard, exécuter chaque script dans un nouveau processus PowerShell 5.1 ouvert dans le dossier du projet :
- `Tests\Verify-StaticSyntax.ps1` : AST, BOM, JSON. Si PSScriptAnalyzer déjà installé, erreurs bloquantes, avertissements à revoir; l'absence est signalée. Aucune installation automatique de module.
- `Tests\Toolbox_Tech.Tests.ps1` : assertions sur config, quoting, chemins, redaction, manifeste, JSONL. Les fichiers factices sont créés dans LocalAppData, nettoyage non récursif.
- `Toolbox_Tech.ps1 -NoMenu` : initialisation réelle. Vérifier le dossier de session et les ACL.
Conserver les preuves, sorties et codes de retour. Toute erreur = NO-GO.

## 4. Matrice de recette (NON TESTÉE)
| ID | Scénario | Critère d'acceptation |
|---|---|---|
| R01 | Chemin avec espaces, accent, apostrophe, ! | Menu standard opérationnel, code retour correct. |
| R02 | PS7/32 bits sur OS 64 bits, archive incomplète | Arrêt explicite; pas de module exécuté en contexte invalide. |
| R03 | GPO restrictive / non signé | Blocage respecté, pas de modification de stratégie. |
| R04 | Répertoire portable lancé élevé et ACL non sûres | Refus. Installation contrôlée : lancement élevé après validation. |
| R05 | SID explicite invalide et profil étranger | Pas de bascule implicite; opérations utilisateur en admin distinct SKIPPED. |
| R06 | JSON cassé, types invalides, confirm false | Défauts sûrs, avertissement; confirmation Entrée/N annule et double confirmation exacte requise. |
| R07 | ProfileList, OneDrive redirigé, ruche non montée, multi-session | Cible correcte ou blocage; pas de lecture du coffre étranger; pas de montage de NTUSER.DAT. |
| R08 | Diagnostics W10/W11 FR/EN, VM sans batterie et SMART | Pas de faux résultat sain pour données absentes; vérifier avec outil OEM. |
| R09 | Réseau offline/proxy/portail captif/VPN/Entra | Statuts distincts; confirmation avant accès Internet; aucun secret Wi-Fi. |
| R10 | SFC/DISM/CHKDSK sur snapshot | Vérifier sortie, état final et absence de redémarrage forcé; délais; vérifier code et journaux natifs. |
| R11 | TEMP factice ancien/récent, fichier verrouillé, jonction | Seulement fichiers directs anciens éligibles; témoin hors cible inchangé; simulation n'écrit rien. |
| R12 | Teams fermé/ouvert | Refus en cours; caches ciblés renommés, récupération manuelle possible. |
| R13 | Reset WU, purge spooler, install INF, repair Office | SKIPPED sans changement. |
| R14 | Inventaire/exports pilotes; file imprimante locale et réseau | Dossier privé; pas d'installation; test réseau refusé. |
| R15 | Copie locale sur disque test, racine, vide, noms accentués, fichier modifié | Exclusion/avertissement visible, manifesto vérifié; comparer SHA256 source/dest. |
| R16 | Jonction, placeholder cloud, EFS, UNC, ADS, destination enfant/parent | Refus/exclusion; fichiers témoins intacts. |
| R17 | Manifeste v2.0, corrompu ou fichier altéré; destination existante | Refus ou dossier Restore neuf; jamais de fusion ni écrasement. |
| R18 | Deux lancements simultanés et changement de cible | GUID distincts; alias cible cohérent; aucun ancien rapport dans ZIP. |
| R19 | Secret factice dans résultat, XML, nom contenant HTML | Journal minimal sans secret; HTML inerte; revoir manuellement exports détaillés. |
| R20 | Log corrompu, dossier non accessible, espace faible | Erreur explicite; rejet du rapport incomplet, aucune purge automatique. |
| R21 | Timeout commande parent/enfant | Retour borné ou avertissement; ne pas relancer une action système potentiellement active. |
| R22 | ZIP session | 3 entrées vérifiées, pas de fichiers d'autres sessions ni de données détaillées. |

## 5. Recette spécifique RC2
| ID | Scénario | Critère d'acceptation |
|---|---|---|
| R23 | Cinq portées Undefined, Restricted effective, compte standard | Confirmation; N ou timeout = aucun lancement. O = RemoteSigned du seul enfant, aucune portée persistante changée. |
| R24 | Stratégie explicite Restricted/AllSigned, GPO, fichier marqué téléchargé | Politique respectée; aucune tentative de déblocage automatique. |
| R25 | Console classique, ISE, entrée redirigée | Menu console classique; refus explicite ISE/redirection; -NoMenu réservé à l'initialisation. |
| R26 | TCP boucle locale (écoute temporaire de test), port fermé, saisie vide/invalide | OK + TCP_OPEN; WARNING + TCP_REFUSED si refus explicite; ERROR + TCP_INPUT_INVALID. |
| R27 | Test DNS/timeout réseau de laboratoire autorisé | Motif stable par SocketErrorCode; pas de test Internet automatique. |
| R28 | HTML/MD, R→7, ZIP, rapport altéré | Motifs validés; aucun détail libre; synthèse technicien hors ZIP; révision du contenu avant partage. |
| R29 | Menu détail, inventaire long, accents FR | Affichage local lisible, limite annoncée; rapport détaillé dédié inchangé. |
| R30 | Redémarrage en attente, OneDrive, événements récents | Avertissements expliqués; aucune réparation ou relance automatique. |

## 6. Décision
NO-GO tant que R01–R30 et les tests automatisés n'ont pas été exécutés et les anomalies corrigées. Faire tester sur une VM propre, puis un poste pilote, puis déployer par le SI. La compatibilité Windows 10/11 et PS 5.1 est une cible, non une validation acquise.

## Liens de référence Microsoft
- PowerShell Start-Process : https://learn.microsoft.com/powershell/module/microsoft.powershell.management/start-process?view=powershell-5.1
- Stratégies d'exécution : https://learn.microsoft.com/powershell/module/microsoft.powershell.core/about/about_execution_policies?view=powershell-5.1
- Robocopy : https://learn.microsoft.com/windows-server/administration/windows-commands/robocopy
