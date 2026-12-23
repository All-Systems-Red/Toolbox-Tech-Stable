# Rapport de validation — Toolbox Tech v2.2

Date : 23 décembre 2026. Périmètre : Windows 11 x64, mode standard.

## Preuves rapportées pendant la recette RC1 + GUI-001

- Archive RC1 : SHA-256 5418CF1984380F94C6A9E113A764CBF6AC3EE1E1ECA1B881C8D7D95B8294D44E, concordance confirmée.
- Compilation RC1 : SDK .NET 10.0.405, Windows PowerShell 5.1, publication x64 autonome réussie (8,2 s).
- 19 scripts AST/BOM, 15 empreintes, JSON valide ; moteur 73 PASS / 0 FAIL ; intégration 50 PASS / 0 FAIL. Les trois codes de sortie valent 0, sur RC1 puis sur GUI-001 (sorties PowerShell fournies).
- 26/26 outils du mode normal déclarés conformes (20 OK, 6 WARNING justifiés, dont imprimantes ensuite vérifiées). TCP ouvert/fermé distingué en GUI, déclaré conforme.
- Refus de la stratégie temporaire, refus en élévation, fermeture moteur, navigation, lancement local standard et refus du mode sauvegarde sur compte Entra ID : déclarés conformes.
- Correctif GUI-001 déclaré conforme à 1366 x 768, 100 %, puis à 125 % et 150 %.
- Fonctionnement sur un second poste sans SDK .NET et accord de diffusion du SI : déclarés conformes par le technicien.
- Les cinq actions de sauvegarde restent expérimentales, strictement réservées à la recette locale ; aucune homologation de sauvegarde de production.

## Ce qui a changé dans l'archive de promotion

Reproduction du correctif GUI-001 et mise à jour des références de version. Les seules modifications fonctionnelles concernent l'affichage. Le texte des titres de rapports et l'assertion associée sont ajustés. Le manifeste moteur et les empreintes intégrées concordent après mise à jour. Pas de modification des autres modules ou des garde-fous.

## Décision

Recette de référence favorable selon les résultats transmis. **Paquet binaire final 2.2.0 non compilé ici :** ne pas diffuser avant la compilation Windows, les trois tests sur les sources finales, le contrôle du démarrage, du titre de rapport, de l'absence de sauvegarde en mode normal et de la portabilité du dossier final. Joindre les preuves locales et empreintes de distribution sans données identifiantes.


## Complément — finalisation de la Stable
Les trois suites sur les sources Stable renommées ont été exécutées sur Windows le 23 décembre 2026 : 19 AST/BOM, 15 empreintes, JSON valide ; 73 PASS / 0 FAIL ; 50 PASS / 0 FAIL dont titre Stable. Les cinq derniers contrôles (mode recette Entra ID, TCP ouvert/fermé, affichage 125/150 %, portabilité du correctif, autorisation de diffusion) ont été déclarés conformes par le mainteneur. Le crédit J. Mouton a été confirmé par capture après recompilation. Le présent dépôt public reproduit ce crédit dans le XAML et ajoute des fichiers de licence/documentation ainsi que leur copie dans le build. Aucun nouveau test Windows n’a été exécuté sur cet import public. Aucun binaire final n’est disponible dans ce dépôt à cette date.
