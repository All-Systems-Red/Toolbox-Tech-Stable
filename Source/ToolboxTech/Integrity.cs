using System.IO;
using System.Security.Cryptography;

namespace ToolboxTech;

internal static class Integrity
{
    private static readonly Dictionary<string,string> Expected = new()
    {
        ["Bridge/GuiWorker.ps1"] = "49B58FE042D1A9414FBA53C354F844F9280C6C2B6B56E8CC6D4689776EC07E8D",
        ["Bridge/LocalActions.ps1"] = "A9DC788B96A887AEBE7FCF1F6FFB4E02658CFD2E632AB2A8EBFFCB4CAA9E864F",
        ["Engine/Config/Settings.json"] = "6B50C36D06457F6C4B324779F24382ABB80319DF18EEC60CFD012E37788552D9",
        ["Engine/Modules/Backup.ps1"] = "E3344A892B8ECCAAFB5B3B32EBE7BF1ACE32FC42B603C9056F60A1A6D6F8044C",
        ["Engine/Modules/Core.ps1"] = "5D2DE481BE0C239BEFAB5B60008E0B2A8C66A24BE98E82FE0D484823DC888A64",
        ["Engine/Modules/Diagnostic.ps1"] = "8BED811E0F403503A28A453C1CFFEF569F430F53A98B547364DD2D57CF887E94",
        ["Engine/Modules/Drivers.ps1"] = "99A9ED2F7841FB7D644891D5824C638916F442A4634DCA188FBED85EE74361C2",
        ["Engine/Modules/Hardware.ps1"] = "041622140FFEF15A501B88AC145C206C4230DE844D7C30950F825FBD06C16072",
        ["Engine/Modules/Maintenance.ps1"] = "A2D713329FCCBEBBB275CDF9786B9921A61EAB52FE2C64CD5AB089E2FD4D63B0",
        ["Engine/Modules/Microsoft365.ps1"] = "1060B2C579B1326743753E80D188A193CF8EF68912EA9117CF7490620661B4D4",
        ["Engine/Modules/Network.ps1"] = "A33C2599C4DD3B546BF8119E2BA9F38A3B7E8F5A1205E8CB658BB1410FB85D15",
        ["Engine/Modules/Printers.ps1"] = "E439A9924270440B9046F8983435BB6ABFEF894D0BC28F5AEEA07E242F115DDE",
        ["Engine/Modules/Reports.ps1"] = "73DD580A0A6DF212A82B1B1D0CD2ABD7E3E3B76CBDD55370F2410B21FB9E078B",
        ["Engine/Modules/Users.ps1"] = "52D78D82C368BA958E1A528F462E93121CFAB6EDBA03CD15D1DD40FB91878EC0",
        ["Engine/Modules/Utilities.ps1"] = "0234F2E2486794149E5E97A17DC4E8907CAFD612E44C71E0CB645A65B1A1109C",
    };
    internal static void Verify()
    {
        string root = Path.GetFullPath(AppContext.BaseDirectory);
        string? driveRoot = Path.GetPathRoot(root);
        if (string.IsNullOrEmpty(driveRoot) || root.StartsWith(@"\\",StringComparison.Ordinal))
            throw new InvalidOperationException("Lancement depuis un dossier local uniquement.");
        var type = new DriveInfo(driveRoot).DriveType;
        if (type is not (DriveType.Fixed or DriveType.Removable))
            throw new InvalidOperationException("Lecteur non pris en charge.");
        foreach (var pair in Expected)
        {
            var file = Path.Combine(root,pair.Key.Replace('/',Path.DirectorySeparatorChar));
            for (FileSystemInfo? item = new FileInfo(file); item != null;
                 item = item is FileInfo f ? f.Directory : ((DirectoryInfo)item).Parent)
            {
                if (!item.Exists) throw new FileNotFoundException("Composant manquant : "+pair.Key);
                if ((item.Attributes & FileAttributes.ReparsePoint) != 0)
                    throw new InvalidOperationException("Composant redirigé refusé : "+pair.Key);
            }
            using var stream = File.OpenRead(file);
            string hash = Convert.ToHexString(SHA256.HashData(stream));
            if (!string.Equals(hash,pair.Value,StringComparison.Ordinal))
                throw new InvalidDataException("Empreinte invalide : "+pair.Key);
        }
    }
}
