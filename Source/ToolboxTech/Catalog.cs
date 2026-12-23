using System.Windows.Media;

namespace ToolboxTech;

public sealed record CategoryDef(string Id, string Label, string Heading, bool Enabled = true);
public sealed record ToolDef(string Id, string Category, string Title, string Description, bool Enabled, string Badge, string Note)
{
    public Brush BadgeColor => !Enabled ? Brushes.LightSlateGray :
        Id.StartsWith("reports.") || Id.StartsWith("backup.") || Id == "hardware.battery" || Id == "network.tcp" ? Brushes.Khaki : Brushes.LawnGreen;
}
internal static class Catalog
{
    internal static readonly CategoryDef[] Categories =
    [
        new("all", "[*] Tous les outils", "TOUS LES OUTILS"),
        new("hardware", "[1] Matériel", "MATÉRIEL"),
        new("diagnostic", "[2] Système & journaux", "SYSTÈME & JOURNAUX"),
        new("network", "[3] Réseau & connectivité", "RÉSEAU & CONNECTIVITÉ"),
        new("maintenance", "[4] Maintenance Windows", "MAINTENANCE WINDOWS"),
        new("drivers", "[5] Pilotes & périphériques", "PILOTES & PÉRIPHÉRIQUES"),
        new("printers", "[6] Imprimantes", "IMPRIMANTES"),
        new("users", "[7] Profils & OneDrive", "PROFILS & ONEDRIVE"),
        new("m365", "[8] Microsoft 365", "MICROSOFT 365"),
        new("backup", "[9] Sauvegarde — recette", "SAUVEGARDE — RECETTE"),
        new("reports", "[R] Rapports & audit", "RAPPORTS & AUDIT"),

    ];
    private static ToolDef Read(string id,string cat,string title,string desc) =>
        new(id,cat,title,desc,true,"Lecture","Contrôle local sans modification système. Les détails sont réservés au technicien.");
    private static ToolDef Report(string id,string title,string desc) =>
        new(id,"reports",title,desc,true,"Rapport + confirmation","Export local de la session pseudonymisée. Vérifier avant partage.");
    internal static readonly ToolDef[] Tools =
    [
        Read("hardware.inventory","hardware","Inventaire du poste","Modèle, CPU, RAM, GPU, BIOS, Secure Boot et TPM."),
        Read("hardware.storage","hardware","Santé des disques et espace libre","SMART si disponible, volumes et seuils d’espace."),
        new("hardware.battery","hardware","Rapport batterie","Rapport powercfg local avec autorisation ; droits Windows selon le poste.",true,"Rapport + confirmation","Le rapport batterie détaillé peut contenir des identifiants. Ne pas partager sans relecture."),

        Read("diagnostic.errors","diagnostic","Erreurs et événements critiques","Journaux Système et Application."),
        Read("diagnostic.crash","diagnostic","Historique des incidents","Arrêts inattendus et écrans bleus."),
        Read("diagnostic.services","diagnostic","Services Windows essentiels","État des services du poste."),
        Read("diagnostic.reboot","diagnostic","Redémarrage en attente","Indicateurs système de redémarrage."),

        Read("network.adapters","network","Cartes réseau et configuration IP","Interfaces, passerelles et DNS."),

        new("network.tcp","network","Test de port TCP","Connexion TCP à un hôte et un port autorisés.",true,"Test réseau + confirmation","Un seul port sur une cible autorisée. Délai de connexion : 5 s."),
        Read("network.wifi","network","État Wi-Fi","Interface et connexion actuelles."),
        new("network.wifi.profile","network","Sécurité du profil Wi-Fi","Authentification et chiffrement, sans clé.",true,"Lecture","Saisir le nom exact du profil Wi-Fi enregistré. Aucune clé demandée."),
        Read("network.proxy","network","Proxy et VPN","Paramètres proxy et état VPN du compte exécutant."),

        Read("maintenance.temp.plan","maintenance","Nettoyage TEMP : simulation","Comptage des anciens fichiers directs, aucun effacement."),

        Read("drivers.list","drivers","Inventaire des pilotes tiers","Liste pnputil."),
        Read("drivers.errors","drivers","Périphériques en erreur","Codes PnP."),

        Read("printers.inventory","printers","Inventaire des imprimantes","Imprimantes et ports."),

        Read("users.list","users","Profils locaux","Inventaire des profils."),

        Read("users.folders","users","Dossiers connus et OneDrive","Redirections et état OneDrive, sans exploration du cloud."),
        Read("users.drives","users","Lecteurs réseau persistants","Configuration du profil cible."),

        Read("m365.office","m365","Installation Office","Version, canal et Click-to-Run."),
        Read("m365.outlook","m365","Diagnostic Outlook","Profils et métadonnées OST/PST des dossiers directs ; aucun contenu ouvert."),
        Read("m365.teams","m365","Diagnostic Teams","Classic et New Teams."),

        new("backup.plan","backup","Plan de sauvegarde","Compte de test local uniquement : sources locales et exclusions.",true,"Recette locale","Données factices uniquement. Aucun fichier copié."),
        new("backup.sim","backup","Simulation de sauvegarde","Compte local de test : validation du plan et de la destination.",true,"Recette locale","Aucune copie. Les destinations doivent être locales et distinctes."),
        new("backup.copy","backup","Sauvegarde Robocopy","Compte local de test, données factices, copie vérifiée.",true,"Double confirmation","Limite de recette : 256 Mio et 2 000 fichiers. Aucune sauvegarde de production."),
        new("backup.verify","backup","Vérification du manifeste","Compte local de test : simulation de restauration.",true,"Recette locale","Choisir une sauvegarde de test contenant directement le manifeste."),
        new("backup.restore","backup","Restauration","Compte local de test, dossier neuf sans écrasement.",true,"Double confirmation","Limite de recette : 256 Mio et 2 000 fichiers. Sauvegardes de test uniquement."),
        Report("reports.audit","Audit global rapide","8 contrôles locaux sans test Internet automatique + rapport HTML."),
        Report("reports.html","Rapport HTML de session","Tableau minimal des résultats et motifs."),
        Report("reports.markdown","Rapport Markdown de session","Synthèse minimale éditable."),

        Report("reports.technician","Synthèse technicien HTML","Résultats et conseils génériques."),

    ];
}
