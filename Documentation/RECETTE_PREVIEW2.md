# Recette PC Windows 11 — Toolbox Tech v2.2 Portable Preview 2

**Base historique :** Preview 1, exécutée le 23/12/2026 sur un compte Entra ID standard. Les 8 diagnostics et 3 exports ont été exercés. Les rapports contiennent 4 avertissements de diagnostic et aucune erreur enregistrée ; le dernier export HTML technicien est attesté par le fichier lui-même. Cette recette de la Preview 1 ne certifie pas la Preview 2.

## A. Compilation

Extraire cette nouvelle archive dans un nouveau dossier local. Conserver la Preview 1 intacte. PowerShell 5.1 standard, à la racine du dossier extrait :

```powershell
& "$env:ProgramFiles\dotnet\dotnet.exe" --list-sdks
.\Build-Preview.cmd
$LASTEXITCODE
```

Le SDK .NET 10 x64 est requis pour compiler. Le runtime Windows Desktop .NET 10 x64 suffit pour lancer le résultat. Si le SDK n'apparaît pas, vérifier son installation autorisée sur le poste de compilation ; ne pas modifier le PATH système d'un poste administré sans validation. La publication ne remplace jamais une sortie existante.

## B. Lancement portable

Double-cliquer sur `Lancer-Toolbox.cmd` à la racine ou sur `dist\ToolboxTech_Portable_Preview\ToolboxTech.exe`. Le dossier de publication entier doit rester ensemble.

- Session standard : démarrage sans UAC.
- Si les cinq stratégies sont Undefined et que Restricted est effective : une confirmation explicite propose RemoteSigned uniquement pour le processus moteur. Refuser une première fois sur le PC de recette, vérifier le bouton Reconnecter le moteur, puis accepter uniquement si le SI autorise.
- Si la stratégie est déjà RemoteSigned : lancement normal sans modification. Une stratégie explicite Restricted n'est pas remplacée.
- Si AppLocker, WDAC, AllSigned ou une autre stratégie refuse le script, respecter le refus. Aucune suppression du marquage Internet et aucun Bypass automatique. Le détail stderr est local, non exporté.
- La sonde de démarrage lit les stratégies et les marques Zone.Identifier des fichiers connus ; ce contrôle des marques n'est pas une analyse de réputation ou une garantie de signature.
- Vérifier le menu Entra ID grisé et les actions sensibles désactivées. Cliquer sur Paramètres de session : le contexte, le dossier et la stratégie détectée doivent être lisibles.

## C. Recette des 21 actions

Cocher après exécution et examen du résultat local. WARNING/SKIPPED peuvent être normaux selon le poste ; ERROR exige une analyse. Aucun accès à un autre compte, aucune réparation ni suppression.

| N° | Outil | Attendu |
|---:|---|---|
| 1 | Inventaire du poste | Modèle, CPU, RAM et état lisible |
| 2 | Santé des disques | Volumes et état disponible |
| 3 | Événements critiques | Résultat et motif |
| 4 | Historique des incidents | Résultat et motif |
| 5 | Services essentiels | Statuts cohérents |
| 6 | Redémarrage en attente | Lecture uniquement |
| 7 | Cartes réseau | IP/DNS locaux |
| 8 | Port TCP local | 127.0.0.1:1, refus attendu si fermé ; consentement obligatoire |
| 9 | Statut Wi-Fi | Interface, ou SKIPPED sans Wi-Fi |
| 10 | Sécurité profil Wi-Fi | Nom exact d'un profil connu et autorisé ; aucun mot de passe ; tester un nom inexistant |
| 11 | Pilotes tiers | Inventaire pnputil ; avertissement si format non interprété |
| 12 | Périphériques en erreur | Codes PnP |
| 13 | Imprimantes | Inventaire et ports ; aucun travail lancé |
| 14 | Profils locaux | Métadonnées de profils, sélection de cible interdite |
| 15 | Dossiers connus/OneDrive | Compte courant, aucune exploration du cloud |
| 16 | Lecteurs réseau | Registre du compte courant, aucune connexion/suppression |
| 17 | Office | Version/canal, ou SKIPPED |
| 18 | Teams | Indices locaux de présence/cache et processus ; aucune modification |
| 19 | Rapport HTML | Annuler puis confirmer, titre Preview 2 |
| 20 | Rapport MD | Titre Preview 2, aucune donnée brute |
| 21 | Synthèse technicien HTML | Conseils, titre Preview 2 |

Les détails visibles peuvent contenir des noms, chemins, adresses et identifiants de périphériques. Ils restent locaux. Ne pas les diffuser ; les exports minimaux sont pseudonymisés, pas anonymisés.

## D. Tests automatisés

Sur une console Windows PowerShell 5.1 standard, à la racine, en respectant les politiques du SI :

```powershell
.\Engine\Tests\Verify-StaticSyntax.ps1
.\Engine\Tests\Toolbox_Tech.Tests.ps1
.\Tests\Test-Preview.ps1
```

Le smoke test requiert une politique autorisant ces scripts. Il lance des diagnostics réels du poste, ne teste pas un profil Wi-Fi valide (nécessite nom exact) et ne transmet aucun test TCP externe. Il conserve les rapports de test et vérifie aussi les refus. Une réponse ERROR est distincte d'un contrat protocolaire valide et fait échouer la recette.

## E. Tests de sécurité complémentaires

- Quitter et vérifier qu'aucun moteur de cette session ne subsiste.
- Reconnexion crée une nouvelle session (résultats GUI précédents effacés).
- Test d'intégrité sur une copie de la publication : modifier un module non utilisé au démarrage et vérifier le refus avant lecture PowerShell. Ne jamais modifier l'archive de référence.
- Tester le refus en mode administrateur, sur un PC de test uniquement.
- Refuser la confirmation d'export et de TCP ; aucune action moteur.
- Les modules sources historiques intègrent d'autres fonctions, mais la liste fermée du pont n'autorise aucune opération de maintenance, Entra, saisie de commandes, changement de profil, lecture de coffre d'identifiants, sauvegarde/restauration.

**Non validé ici :** compilation .NET/WPF, syntaxe AST PowerShell, exécution Windows de cette Preview 2. Garder la mention Preview jusqu'aux tests réels.
