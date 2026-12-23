using System.Diagnostics;
using System.IO;
using System.Security.Principal;
using System.Text;
using System.Text.Json;

namespace ToolboxTech;

internal sealed class WorkerClient : IDisposable
{
    private Process? _process;
    private readonly object _errorLock = new();
    private readonly StringBuilder _localError = new();
    internal string PolicySummary { get; private set; } = "Non vérifiée";
    private sealed record PolicyProbe(string Effective, bool AllUndefined, string Tagged, string Summary);
    internal bool IsConnected => _process is { HasExited: false };
    internal async Task<JsonElement> StartAsync(bool enableBackupRecipe, Func<bool> authorizeTemporaryPolicy)
    {
        if (!Environment.Is64BitProcess || !OperatingSystem.IsWindowsVersionAtLeast(10,0,22000) ||
            System.Runtime.InteropServices.RuntimeInformation.OSArchitecture != System.Runtime.InteropServices.Architecture.X64)
            throw new InvalidOperationException("Windows 11 x64 requis.");
        using var identity = WindowsIdentity.GetCurrent();
        if (new WindowsPrincipal(identity).IsInRole(WindowsBuiltInRole.Administrator))
            throw new InvalidOperationException("Session élevée refusée : ouvrir normalement, sans administrateur.");
        Integrity.Verify();
        var exe = Path.Combine(Environment.SystemDirectory,"WindowsPowerShell","v1.0","powershell.exe");
        var policy = await ProbePolicyAsync(exe);
        PolicySummary = policy.Summary;
        bool temporary = false;
        if (policy.Effective == "Restricted")
        {
            if (!policy.AllUndefined)
                throw new InvalidOperationException("Stratégie Restricted explicitement définie : aucun changement autorisé. " + policy.Summary);
            if (!authorizeTemporaryPolicy())
                throw new InvalidOperationException("Autorisation ponctuelle refusée. Aucun moteur lancé.");
            // Recheck, never override an explicitly configured policy.
            policy = await ProbePolicyAsync(exe);
            if (!policy.AllUndefined || policy.Effective != "Restricted")
                throw new InvalidOperationException("Les stratégies ont changé : relancer le contrôle.");
            temporary = true;
            PolicySummary = policy.Summary + " ; demande RemoteSigned limitée au moteur";
        }
        // Preserve existing explicit policies. Internet tags are reported, never removed.
        if (policy.Tagged.Length > 0) PolicySummary += " ; fichiers marqués : " + policy.Tagged;
        Integrity.Verify();
        var psi = new ProcessStartInfo
        {
            FileName = exe, WorkingDirectory = Environment.SystemDirectory,
            UseShellExecute = false, CreateNoWindow = true,
            RedirectStandardInput = true, RedirectStandardOutput = true, RedirectStandardError = true,
            StandardInputEncoding = new UTF8Encoding(false),
            StandardOutputEncoding = new UTF8Encoding(false),
            StandardErrorEncoding = new UTF8Encoding(false)
        };
        foreach (var arg in new[] {"-NoLogo","-NoProfile","-NonInteractive"}) psi.ArgumentList.Add(arg);
        if (temporary) { psi.ArgumentList.Add("-ExecutionPolicy"); psi.ArgumentList.Add("RemoteSigned"); }
        psi.ArgumentList.Add("-File");
        psi.ArgumentList.Add(Path.Combine(AppContext.BaseDirectory,"Bridge","GuiWorker.ps1"));
        if (enableBackupRecipe) psi.ArgumentList.Add("-EnableBackupRecipe");
        lock (_errorLock) _localError.Clear();
        _process = new Process { StartInfo = psi };
        // Bounded stderr, displayed only locally on failure; never included in exports.
        _process.ErrorDataReceived += (_,e) =>
        {
            if (string.IsNullOrWhiteSpace(e.Data)) return;
            lock (_errorLock)
            {
                if (_localError.Length < 2400)
                    _localError.AppendLine(e.Data[..Math.Min(e.Data.Length, 2400-_localError.Length)]);
            }
        };
        try
        {
            if (!_process.Start()) throw new InvalidOperationException("Démarrage du moteur impossible.");
            _process.BeginErrorReadLine();
            using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(60));
            var ready = await ReceiveAsync(timeout.Token);
            if (Value(ready,"Kind") != "ready")
                throw new InvalidOperationException("Initialisation refusée : " + Value(ready,"Message"));
            if (Value(ready,"EngineVersion") != "2.1 RC4a")
                throw new InvalidDataException("Version du moteur inattendue.");
            if (ready.GetProperty("LocalRecipe").GetBoolean() && !enableBackupRecipe)
                throw new InvalidDataException("Mode recette inattendu.");
            return ready;
        }
        catch { Abort(); throw; }
    }

    internal async Task<JsonElement> RunAsync(string id, string target, string port, bool confirmed, string source, Func<JsonElement,(bool Accepted,string Phrase)> confirmAction)
    {
        if (!IsConnected) throw new InvalidOperationException("Moteur hors ligne.");
        var requestId = Guid.NewGuid().ToString("N");
        using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(id.StartsWith("backup.") ? 900 : 180));
        try
        {
            var request = JsonSerializer.Serialize(new { RequestId=requestId, ActionId=id, Target=target, Port=port, Confirmed=confirmed, Source=source });
            await _process!.StandardInput.WriteLineAsync(request.AsMemory(),timeout.Token);
            await _process.StandardInput.FlushAsync(timeout.Token);
            var result = await ReceiveAsync(timeout.Token);
            if (Value(result,"Kind")=="confirm")
            {
                string nonce=Value(result,"Nonce");
                string expected=id switch { "hardware.battery"=>"CONFIRMER", "backup.copy"=>"SAUVEGARDER", "backup.restore"=>"RESTAURER", _=>"" };
                bool needsDouble=id is "backup.copy" or "backup.restore";
                if (Value(result,"RequestId")!=requestId || expected.Length==0 || Value(result,"Phrase")!=expected ||
                    result.GetProperty("Double").GetBoolean()!=needsDouble || !Guid.TryParseExact(nonce,"N",out _))
                    throw new InvalidDataException("Demande de confirmation inattendue.");
                var decision=confirmAction(result);
                var answer=JsonSerializer.Serialize(new{Kind="confirmation",RequestId=requestId,Nonce=nonce,Accepted=decision.Accepted,Phrase=decision.Phrase});
                await _process.StandardInput.WriteLineAsync(answer.AsMemory(),timeout.Token);
                await _process.StandardInput.FlushAsync(timeout.Token);
                result=await ReceiveAsync(timeout.Token);
            }
            if (Value(result,"RequestId") != requestId ||
                Value(result,"Kind") is not ("result" or "rejected") ||
                Value(result,"Status") is not ("OK" or "WARNING" or "ERROR" or "SKIPPED" or "CANCELLED"))
                throw new InvalidDataException("Réponse du moteur inattendue.");
            return result;
        }
        catch { Abort(); throw; }
    }

    private async Task<JsonElement> ReceiveAsync(CancellationToken token)
    {
        int ignored = 0;
        while (true)
        {
            string? line = await _process!.StandardOutput.ReadLineAsync(token);
            if (line is null)
            {
                int? code = null;
                try { if (_process.WaitForExit(2000)) { code = _process.ExitCode; } } catch { }
                string error;
                lock (_errorLock) error = _localError.ToString().Trim();
                throw new InvalidOperationException("Moteur arrêté (code " + (code?.ToString() ?? "?") + "). " +
                    PolicySummary + (error.Length > 0 ? "\n\nErreur locale PowerShell :\n" + error : "\nAucun détail stderr disponible."));
            }
            if (!line.StartsWith("TBX:",StringComparison.Ordinal))
            {
                if (++ignored > 10000) throw new InvalidDataException("Sortie inattendue du moteur.");
                continue;
            }
            if (line.Length > 1_000_000) throw new InvalidDataException("Réponse trop volumineuse.");
            using var doc = JsonDocument.Parse(line[4..]);
            return doc.RootElement.Clone();
        }
    }

    private static async Task<PolicyProbe> ProbePolicyAsync(string exe)
    {
        const string command = """
            $ErrorActionPreference='Stop'
            [Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
            $scopes=@(Get-ExecutionPolicy -List | ForEach-Object { [pscustomobject]@{Scope=[string]$_.Scope;Policy=[string]$_.ExecutionPolicy} })
            $paths=@('Bridge/GuiWorker.ps1','Bridge/LocalActions.ps1','Engine/Config/Settings.json','Engine/Modules/Core.ps1','Engine/Modules/Utilities.ps1','Engine/Modules/Hardware.ps1','Engine/Modules/Diagnostic.ps1','Engine/Modules/Network.ps1','Engine/Modules/Drivers.ps1','Engine/Modules/Printers.ps1','Engine/Modules/Users.ps1','Engine/Modules/Microsoft365.ps1','Engine/Modules/Backup.ps1','Engine/Modules/Maintenance.ps1','Engine/Modules/Reports.ps1')
            $tagged=@(foreach($relative in $paths) {
                $file=Join-Path $env:TBX_PREVIEW_ROOT $relative
                if (Get-Item -LiteralPath $file -Stream Zone.Identifier -ErrorAction SilentlyContinue) { $relative }
            })
            [pscustomobject]@{Effective=[string](Get-ExecutionPolicy);Scopes=$scopes;Tagged=$tagged} | ConvertTo-Json -Compress -Depth 4
            """;
        var psi = new ProcessStartInfo
        {
            FileName = exe, WorkingDirectory = Environment.SystemDirectory,
            UseShellExecute = false, CreateNoWindow = true,
            RedirectStandardOutput = true, RedirectStandardError = true,
            StandardOutputEncoding = new UTF8Encoding(false), StandardErrorEncoding = new UTF8Encoding(false)
        };
        psi.Environment["TBX_PREVIEW_ROOT"] = AppContext.BaseDirectory;
        foreach (var arg in new[]{"-NoLogo","-NoProfile","-NonInteractive","-Command",command}) psi.ArgumentList.Add(arg);
        using var probe = new Process { StartInfo = psi };
        using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(15));
        try
        {
            if (!probe.Start()) throw new InvalidOperationException("Sonde de stratégie non démarrée.");
            var outputTask = probe.StandardOutput.ReadToEndAsync(timeout.Token);
            var errorTask = probe.StandardError.ReadToEndAsync(timeout.Token);
            await probe.WaitForExitAsync(timeout.Token);
            string output = await outputTask;
            string error = await errorTask;
            if (probe.ExitCode != 0 || output.Length > 20000)
                throw new InvalidOperationException("Sonde PowerShell en erreur (code " + probe.ExitCode + "). " + error[..Math.Min(error.Length,1000)]);
            using var doc = JsonDocument.Parse(output);
            var root = doc.RootElement;
            var scopes = root.GetProperty("Scopes").EnumerateArray().ToArray();
            string[] names = ["MachinePolicy","UserPolicy","Process","CurrentUser","LocalMachine"];
            if (scopes.Length != names.Length || !names.All(n => scopes.Count(i=>Value(i,"Scope")==n)==1))
                throw new InvalidDataException("Stratégies PowerShell incomplètes ; moteur non lancé.");
            var effective = Value(root,"Effective");
            if (string.IsNullOrEmpty(effective)) throw new InvalidDataException("Stratégie effective inconnue.");
            string tagged = string.Join(", ",root.GetProperty("Tagged").EnumerateArray().Select(i=>i.GetString()));
            string summary = effective + " (" + string.Join(", ",scopes.Select(i=>Value(i,"Scope")+"="+Value(i,"Policy"))) + ")";
            return new(effective,scopes.All(i=>Value(i,"Policy")=="Undefined"),tagged,summary);
        }
        finally
        {
            try { if (!probe.HasExited) { probe.Kill(); probe.WaitForExit(1000); } } catch { }
        }
    }

    internal static string Value(JsonElement item,string key) =>
        item.ValueKind == JsonValueKind.Object && item.TryGetProperty(key,out var v) && v.ValueKind != JsonValueKind.Null
            ? v.ValueKind == JsonValueKind.String ? v.GetString() ?? "" : v.ToString()
            : "";

    private void Abort()
    {
        if (_process is null) return;
        try { if (!_process.HasExited) { _process.Kill(entireProcessTree:true); _process.WaitForExit(1000); } } catch { }
        _process.Dispose();
        _process = null;
    }
    public void Dispose()
    {
        if (_process is null) return;
        try
        {
            _process.StandardInput.Close();
            if (_process.WaitForExit(1500)) { _process.Dispose(); _process = null; return; }
        }
        catch { }
        Abort();
    }
}
