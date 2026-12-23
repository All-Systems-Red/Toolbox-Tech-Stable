# Vérifications statiques — Preview 3

23 décembre 2026.

- 31 identifiants raccordés dans le catalogue et 31 cas de dispatch, correspondance exacte.
- Les 31 références de fonctions de dispatch ont leur définition dans les scripts livrés.
- 4 fichiers XML (XAML, projet, manifest) bien formés, 11 déclarations d'événements XAML avec gestionnaires trouvés.
- 15 empreintes de composants vérifiées ; correspondance de la liste de publication et de la sonde de marquage Internet.
- Tous les scripts PS1 en UTF-8 BOM / CRLF.
- Manifeste du moteur vérifié. Par rapport à Preview 2, seules Backup.ps1, Reports.ps1 et SHA256SUMS.txt changent dans Engine.
- Pas de nouveaux appels d'élévation, de suppression ou de test réseau externe automatique dans le pont.
- Les nouveaux appels de sauvegarde sont soumis à une sélection de compte local, sans élévation. Les copies requièrent un accord de recette et une double confirmation avec identifiant/nonce propres à la requête.
- Les nouveaux tests de contrat sont fournis, mais n'ont pas encore été exécutés sur Windows.

Ces vérifications ne constituent pas une compilation, une validation AST PowerShell 5.1, une preuve de sécurité ou un test d'exécution. En particulier, les délais de copie, la stabilité des sources concurrentes, la gestion réelle des attributs de fichiers et les refus appliqués au compte local et Entra doivent être vérifiés. Ne pas utiliser en production avant recette.
