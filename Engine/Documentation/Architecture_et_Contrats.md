# Architecture et sécurité

Le projet conserve les 12 modules de v2.0. Le point d'entrée impose Windows PowerShell 5.1 Desktop natif et charge Core, Utilities, Users, Hardware, Diagnostic, Network, Maintenance, Drivers, Printers, Microsoft365, Backup, Reports dans cet ordre. Il ne modifie pas la stratégie d'exécution. Les scripts ne sont pas signés.

## Frontières et invariants
- Le lanceur ne relaie aucun argument libre de cmd.exe; les paramètres explicites -TargetUserSid, -NoMenu sont à passer au script depuis PowerShell.
- La distribution élevée est volontairement distincte du mode portable. Les contrôles de chemin et ACL du point d'entrée sont défensifs; ils ne remplacent ni un mécanisme de signature ni un dépôt administrateur réellement non modifiable. Ne jamais lancer un BAT/PS1 non vérifié en administrateur : le script lui-même est déjà exécuté avant ces contrôles.
- Configuration : seuls les nombres bornés connus sont fusionnés. Les champs non numériques, destinations, cibles externes, clés de sécurité, listes de dossiers sont figés. RetentionDays/MaxLogFiles n'entraînent aucune suppression.
- Contexte : SID explicite introuvable/invalide = arrêt, pas de changement silencieux; détection Explorer limitée à la session courante. Mode élevé distinct et même SID élevé interdits pour les écritures utilisateur, coffre et actions dépendantes de la session standard. Ne pas assimiler un profil chargé à une session active.
- Écriture dans un dossier de session dédié à ACL explicites, nouveau fichier par défaut (CreateNew). Aucun ancien rapport orphelin n'est incorporé au ZIP.
- Les journaux sont volontairement minimaux : indicateurs d'action, statut, durée, code retour et alias de cible par session. Aucun stdout/stderr, chemin, compte, mot de passe, événement brut, ou détail arbitraire. Les exports détaillés sont séparés, non automatiquement partagés.
- Les filtres de masquage sont best effort, pas un moteur DLP. Même un rapport détaillé filtré peut contenir des données sensibles. Le ZIP minimal n'est ni chiffré ni signé.
- Le contrôle de chemin n'est PAS une primitive anti-TOCTOU par handle. Les opérations sur les données sont limitées à la session standard cible; utiliser des répertoires de confiance, sans modification concurrente et des supports personnels/protégés. Les liens physiques, modifications concurrentes, flux alternatifs, chemins longs atypiques et droits NTFS inhabituels nécessitent recette.
- Les outils natifs sont sélectionnés dans une liste fixe via le répertoire système. Les arguments variables des nouveaux appels sont vectorisés puis quotés selon les conventions argv Windows. Les anciens appels fixes utilisent une chaîne de paramètres. stdout/stderr sont lus de façon asynchrone; le délai couvre les deux flux et le processus parent. Aucun suivi complet des descendants, pas de plafond absolu de mémoire. En cas de timeout d'une maintenance, aucun Kill brutal; le processus peut continuer. Ne pas relancer avant vérification.
- Le TimeOut d'un appel CIM/HTTP/DNS n'est pas garanti à la milliseconde. L'outil n'est pas prévu pour une orchestration sans surveillance.
- Le lanceur depuis UNC n'est pas un mode homologué. Les actions de copie/écriture excluent UNC et lecteurs mappés reconnus comme réseau. Tester les chemins avec espaces, accents, apostrophes et !.


## Évolution RC2
- FindingCode : motif à vocabulaire fermé et associé au statut. Si absent/incompatible, motif générique; aucune chaîne libre enregistrée. Le journal JSONL RC2 contient cette propriété. Les anciennes sessions RC1 ne sont pas importées.
- HTML minimal et Markdown: motif traduit par catalogue; ZIP limité aux trois fichiers générés de la session. Le HTML technicien utilise les mêmes données pseudonymisées et ajoute des conseils génériques; ce n'est pas un inventaire brut.
- Affichage console local borné à 100 nœuds, 20 éléments par collection et 6 niveaux; détail tronqué signalé. La réduction/masquage et le filtrage console ne garantissent pas l'anonymat.
- ConsoleHost interactif, sans redirection obligatoire pour le menu et la confirmation; ISE reste refusé. -NoMenu garde le comportement d'initialisation uniquement.
