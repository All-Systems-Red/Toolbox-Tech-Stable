# Matrice des corrections par groupe de risques

| Zone | Correction présente dans le code | Limite/validation |
|---|---|---|
| Lot 1A BAT | PS système natif, pas de Bypass ni %* | Recette R01–R03; politique locale peut bloquer |
| Lot 1A chemins | Chemin local absolu, reparse, ADS, racines, système, volumes, overlap bidirectionnel | Race TOCTOU/hardlinks non garantis, R11/R16 |
| Lot 1A confirmations | Confirmation obligatoire, Entrée = non, phrase sensible à la casse | Host non interactif refusé, R06 |
| Lot 1B paramètres | Liste fermée de valeurs numériques bornées; options sécurité fixes | Certains champs historiques indicatifs |
| Lot 1B profil | SID explicite, session Explorer filtrée, expansion cible sans env admin | Résolution variables complexes volontairement incomplète, R05/R07 |
| Lot 1B UAC | Auto-élévation bloquée; installation administrateur et contrôles chemin/ACL avant modules | Confiance de distribution à assurer; R04 |
| Lot 1B logs | Session ACL privée, GUID, métadonnées seulement; aucune rotation destructive | Pas de DLP intégral pour exports détaillés, R18–R20 |
| Lot 1B actions/natif | Contrat unique, deux flux asynchrones, délai flux+processus, liste outils système, quoting pour arguments variables | Processus descendants et mémoire non garantis, R21 |
| Lot 2 | Erreurs par métadonnées, santé indéterminée, consentement réseau, no key clear | Parsers FR/EN et CIM à recetter, R08/R09 |
| Lot 3 | TEMP borné standard, SFC prudent, CHKDSK NTFS fixe, export pilote privé | WU, spooler et installation INF suspendus, R10–R14 |
| Lot 4 | Teams renommage réversible; sauvegarde/restore recodées, manifeste et hashes, pas de fusion | Pas de VSS/ACL/ADS vérifiés, pas de signature manifeste; R12/R15–R17 |
| Lot 5 | Schéma JSONL strict, HTML encodé, ZIP minimal vérifié; purge retirée | Tests Windows non exécutés, R18–R22 |

Cette matrice résume les corrections effectivement réalisées, **pas** l'ensemble des tickets de l'audit précédent ni des anomalies déclarées résolues. Le code historique des diagnostics a été conservé lorsque possible; l'ensemble nécessite une seconde revue indépendante, avec tests Windows.

## RC2
Retours terrain RC1 : politique par défaut Restricted, hôte non interactif, messages TCP, motifs absents de rapports. Correctifs intégrés, non vérifiés dynamiquement en RC2. Voir R23–R30. Aucune réactivation des opérations suspendues.
