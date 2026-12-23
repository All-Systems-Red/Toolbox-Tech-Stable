# Contrôles effectués hors Windows — Preview 2

- Les 4 fichiers XML (XAML, projet, manifest) sont bien formés.
- Les 12 événements XAML ont un gestionnaire déclaré dans MainWindow.xaml.cs.
- Les 21 identifiants actifs du catalogue correspondent exactement aux 21 cas fixes du pont PowerShell.
- Les fonctions appelées par le pont sont définies dans les modules chargés.
- Les 12 empreintes intégrées concordent avec les fichiers effectivement présents et déclarés à la publication.
- Contrôles statiques : demande RemoteSigned uniquement après cinq niveaux Undefined, stratégie effective Restricted, confirmation explicite, puis seconde vérification des stratégies. Aucun Bypass ni Unrestricted automatique.
- Manifeste du moteur validé. Comparaison avec le ZIP RC4a original : seuls Modules/Reports.ps1 (titres) et SHA256SUMS.txt diffèrent.
- GuiWorker.ps1, Test-Preview.ps1 et Reports.ps1 encodés UTF-8 BOM / CRLF.
- Aucune opération de réparation, de changement de profil, d'accès au coffre ou de gestion Entra dans le dispatch.

**Limites :** ces vérifications statiques ne certifient pas la compatibilité effective C#/WPF ni PowerShell 5.1. La Preview 2 n'a pas encore été compilée et testée sous Windows. Tester en environnement autorisé avant diffusion.
