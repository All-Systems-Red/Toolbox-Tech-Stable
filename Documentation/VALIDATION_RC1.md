# Vérifications hors Windows — v2.2 RC1

23 décembre 2026.

- Catalogue épuré : 31 identifiants raccordés et 31 cas de dispatch ; 26 en mode normal et cinq réservés à la recette. Menu [E], carte Entra et autres placeholders retirés.
- 31 références de fonctions définies dans les scripts chargés. Aucun appel de gestion Entra dans le dispatch.
- Les cinq cas de sauvegarde exigent le garde-fou du lancement explicite de recette + compte local standard. Le lanceur normal ne transmet pas l'option de recette.
- 15 empreintes de composants et manifeste du moteur contrôlés. Les modules publiés, sonde de marquage Internet et empreintes concordent.
- Quatre fichiers XML bien formés, onze déclarations d'événements XAML avec gestionnaires trouvés.
- 19 scripts PowerShell contrôlés en UTF-8 BOM/CRLF ; fichiers CMD ASCII/CRLF ; configuration JSON valide.
- Par rapport à Preview 3, seuls le titre des rapports et le manifeste correspondant changent dans Engine. Les limites et confirmations de copie sont conservées.
- Publication autonome x64 configurée ; script de compilation et lanceurs séparés fournis.

**Non exécutés ici :** compilation .NET/WPF, analyse AST Windows PowerShell 5.1, test de compilation autonome et déploiement sans SDK, tests de contrat Windows, recette fonctionnelle. Le paquet n'est pas une version stable homologuée. Les essais et refus de RECETTE_RC1.md doivent être confirmés sur Windows réel.
