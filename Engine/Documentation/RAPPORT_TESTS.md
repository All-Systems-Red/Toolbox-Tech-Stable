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

# RC3 — état de recette

- RC2a : 52 PASS / 0 FAIL, 15 AST/BOM conformes et JSON valide selon les sorties Windows transmises. PSScriptAnalyzer absent. Simulation avec destination locale acceptée, mais Documents exclu à cause d'un point de réanalyse.
- Sur le poste de test, fsutil a retourné 0xA0000003, point de montage, cible Music. Le défaut d'exclusion du dossier entier est confirmé.
- RC3 : correctif de l'inventaire, exclusions explicites Robocopy, manifestes, motif partiel et tests de non-régression. Les tests ajoutés (dont une copie de données factices) restent à exécuter sous Windows PowerShell 5.1. 61 PASS / 0 FAIL a ensuite été constaté sur le PC de recette. La RC4 reste à exécuter.
- Vérifications de livraison : encodages, JSON, liste et empreintes des fichiers, intégrité ZIP, relecture statique. Aucun AST Windows/Robocopy/NTFS exécuté dans le bac à sable Linux. La copie et la restauration réelles du module restent à valider. Aucun test élevé/Entra complet, aucune certification de sécurité.

## Historique (avant les retours RC2a)

# Rapport de vérifications — RC2a, correctif des tests

## Retour utilisateur RC2 sur poste physique
- Windows PowerShell 5.1 Desktop, session non élevée.
- AST, BOM et JSON conformes dans la sortie transmise ; quinze noms de scripts apparaissent deux fois, donc la recette doit être répétée dans un dossier isolé. PSScriptAnalyzer absent.
- **50 PASS / 2 FAIL**. Échecs : HTML minimal avec motif sans détail ; HTML technicien avec conseil. Markdown, masquage, catalogue de motifs, réseau TCP local, manifeste, chemin et JSONL ont passé les assertions.
- Cause probable identifiée dans le code : la comparaison portait sur le HTML brut alors que WebUtility.HtmlEncode encode les caractères de certaines cellules (dont les accents). Ce n'est pas encore une preuve d'absence de défaut de rendu.

## RC2a : vérifications et limites
- Correctif des deux assertions HTML : HtmlDecode en mémoire seulement, contrôle des cellules et du secret factice brut et décodé. Les 52 assertions sont conservées ; les autres restent identiques.
- Vérification AST ciblée : 15 fichiers attendus, chemins directs, erreur en cas de fichier attendu manquant ou de script direct inattendu. Pas de scan récursif des autres copies.
- Les modules, la configuration, le lanceur et le point d'entrée de RC2 restent identiques octet pour octet.
- Vérifications statiques locales : empreintes de base, encodages BOM/CRLF, nombre d'assertions, cohérence des fichiers et intégrité ZIP.
- Aucun re-test Windows de RC2a réalisé par le fabricant. Résultat 52 PASS / 0 FAIL à confirmer sur le poste local avant recette élevée.
- Aucun relâchement des garde-fous, aucune nouvelle action système. Pas de qualification production.

---

# Rapport de vérifications — 2.1 RC2

Date : 22 décembre 2026.

## Éléments fournis par le technicien sur RC1
- Windows 11, Windows PowerShell 5.1, compte standard Entra ID.
- 15 scripts : AST et BOM OK, JSON de configuration valide.
- Suite automatisée : **30 PASS / 0 FAIL**. PSScriptAnalyzer absent.
- Menu et diagnostics matériels, système, réseau, profils, Microsoft 365 et rapport global testés partiellement.
- TCP : deux connexions refusées signalées WARNING; écoute TCP temporaire sur boucle locale détectée OK. Un ERROR initial non reproduit reste sans cause certifiée.
- Des WARNING liés aux événements, au redémarrage et à OneDrive sont observés. Ils ne constituent pas tous un bug.
- La RC1 n'a pas été homologuée en administration ni en sauvegarde/restauration.

## Vérifications RC2 en environnement Linux
- Base RC1 : les 24 fichiers de SHA256SUMS.txt correspondaient aux empreintes avant modification.
- 15 scripts BOM UTF-8/CRLF, lanceur ASCII CRLF, JSON valide, garde-fous textuels : vérifiés. Comparaison lexicale Pygments avec RC1 : aucun nouveau déséquilibre détecté; une particularité de tokenisation héritée dans Users.ps1 (indexation ligne 49, déjà acceptée par l’AST Windows RC1).
- 52 assertions présentes (30 conservées, 22 ajoutées); aucune de ces assertions RC2 n'a été exécutée sous Windows.

## Non exécuté RC2
- AST Windows PowerShell 5.1, PSScriptAnalyzer, exécution réelle du BAT (dont contrôle des politiques), affichage, test TCP et exports.
- Vérification des ACL effectives, administration distincte, compatibilité Windows 10, tests de restauration et opérations maintenance sur snapshot.
- Les contrôles lexicaux ne prouvent pas la validité AST, la sécurité absolue ni une compatibilité intégrale.
- Aucune signature Authenticode. No-go production avant recette R01–R30, validation métier et accord SI. Version **RC2**, pas une stable homologuée.
