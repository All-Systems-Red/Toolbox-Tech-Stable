# Toolbox Tech v2.2 Portable Stable

**Toolbox Tech v2.2.0 Stable — Windows 11 x64 — licence MIT.**

Projet personnel de J. Mouton — all.systems.red.free.fr. 26 outils disponibles en mode normal ; 5 outils de sauvegarde expérimentaux réservés à la recette locale. Le dépôt public contient les sources ; aucun exécutable précompilé n’est joint pour le moment.

Cette version conserve le périmètre RC1 validé en recette et le correctif graphique GUI-001. Le menu [E] Entra ID et les outils non raccordés sont retirés de la GUI. Aucune gestion Entra ID, Microsoft Graph, authentification cloud ou action d'administration de l'annuaire via le pont. Un compte Windows joint à Entra ID reste utilisable comme compte exécutant standard : ce n'est pas une intégration Entra.

![Interface de Toolbox Tech v2.2 Portable Stable](docs/assets/toolbox-tech-stable.webp)

## 1. Compiler

- Sur le PC Windows 11 x64 de recette avec le SDK .NET 10 x64, vérifier la provenance et le SHA-256 de l'archive, puis extraire dans un nouveau dossier local. Conserver les archives RC1 et GUI-001 séparément.
- Exécuter `Build-Stable.cmd`. La publication autonome x64 peut nécessiter un téléchargement autorisé des packs runtime .NET. Ne pas contourner les règles réseau du SI en cas de refus. Le dossier existant n'est jamais écrasé par le script de build.
- Attendre le message [OK] et le code 0, puis exécuter `Lancer-Toolbox.cmd`. La publication est dans `dist\ToolboxTech_Portable_Stable`.
- Copier **tout le dossier de publication**, y compris Bridge, Engine et fichiers runtime éventuellement séparés. Pas d'installateur, ni SDK/.NET Desktop à installer sur le poste destinataire si la publication autonome a réussi. Le moteur conserve la dépendance à Windows PowerShell 5.1 natif x64 et aux fonctionnalités Windows du poste.

Le ZIP contient les sources, pas un EXE précompilé. Les scripts ne sont pas signés Authenticode. Respecter les stratégies d'exécution, AppLocker, WDAC et la politique de votre SI ; l'intégrité SHA-256 ne remplace ni la signature ni la validation de provenance. Avec une politique effective Restricted et cinq niveaux Undefined, l'EXE demande explicitement RemoteSigned uniquement pour le processus du moteur de recette, sans changement persistant. Il refuse de modifier une stratégie explicite Restricted. Aucun Bypass, Unrestricted ou Unblock-File automatique. En production, utiliser le mécanisme de confiance et d'autorisation validé par le SI.

## 2. Périmètre figé

26 actions accessibles au lancement normal :
- Matériel (3), système/journaux (4), réseau (5), maintenance (1 : simulation TEMP), pilotes (2), impression (1), profils (3), Microsoft 365 (3), rapports/audit (4).
- Aucune réparation ni suppression, aucune élévation, aucun changement de profil. Test TCP unitaire sur une cible autorisée après confirmation. Aucun test réseau externe automatique.
- Exports locaux avec consentement. Les détails et certains rapports (batterie) peuvent contenir des identifiants ; les rapports minimaux sont pseudonymisés, pas anonymisés. Relire avant partage.

5 actions supplémentaires sont visibles dans la rubrique « Sauvegarde — recette », mais désactivées au démarrage normal, même sur un compte local.
- Uniquement sur **PC de test autorisé, compte local standard, données factices**, lancer `Lancer-Recette.cmd`. La GUI ET le pont exigent cette demande explicite et un compte local reconnu. Sur un compte de domaine/Entra ou élevé, aucune sauvegarde n'est activée.
- Plan, simulation, copie, vérification du manifeste, restauration distincte ; double confirmation pour les écritures. Pas de sauvegarde de production.
- Utiliser deux dossiers locaux, préexistants, privés et distincts, vérifier leurs permissions. Limites d'inventaire 256 Mio et 2 000 fichiers ; ce ne sont pas des quotas garantis si des fichiers changent pendant la copie. Timeout Robocopy 90 secondes par dossier et délai GUI global 15 minutes. Fermer les applications ; pas de VSS, de sauvegarde cloud, d'ACL/ADS ni de préservation des clés EFS. Le manifeste ne garantit pas la provenance. Les dossiers de copie interrompue sont conservés, non validés.
- Les jonctions exclues sont signalées ; une sauvegarde partielle n'est pas une sauvegarde intégrale du profil.

Le moteur RC4a historique complet est conservé dans Engine pour audit et tests de non-régression. Des fonctions historiques non utilisées par la GUI subsistent dans ce code ; ne pas lancer le point d'entrée historique dans le cadre de ce produit. L'interface et le pont offrent un périmètre fermé de fonctions, pas une frontière de sécurité contre une personne modifiant elle-même les sources ou exécutant d'autres scripts.

## 3. Validation

Dans le dossier source extrait et vérifié, lancer en Windows PowerShell 5.1 standard, si autorisé par le SI :
```powershell
powershell.exe -NoProfile -File .\Tests\Test-Source.ps1
powershell.exe -NoProfile -File .\Engine\Tests\Toolbox_Tech.Tests.ps1
powershell.exe -NoProfile -File .\Tests\Test-Stable.ps1
```
Le dernier script exécute des diagnostics locaux, un test TCP sur boucle locale, des refus d'actions et des exports de session. Il ne fait aucune copie/restauration ; l'option `-EnableBackupRecipe` est réservée à la recette locale. Le rapport batterie est refusé volontairement dans le test automatique. Les validations manuelles restantes sont dans `Documentation\RECETTE_STABLE.md`.

**Validation :** le 23 décembre 2026, les trois suites sur les sources Stable ont rendu un code 0 : 19 scripts et 15 empreintes, 73 assertions moteur et 50 assertions d’intégration réussies. Les 26 outils normaux et les contrôles finaux ont été déclarés conformes par le mainteneur sur Windows. Le crédit auteur a été vérifié visuellement après recompilation. Ce dépôt reproduit les sources Stable et le crédit, sans historique privé ni capture professionnelle ; les changements de documentation et de packaging devront être contrôlés lors d’une nouvelle compilation. Voir [le rapport](Documentation/RAPPORT_VALIDATION.md).

## Licence

[MIT](LICENSE) — Copyright (c) 2026 Julien Mouton. Les composants tiers restent soumis à leurs conditions propres ; voir [mentions](THIRD-PARTY-NOTICES.txt).

[Contribuer](CONTRIBUTING.md) · [Sécurité](SECURITY.md)
