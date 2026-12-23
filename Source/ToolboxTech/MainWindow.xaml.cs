using System.ComponentModel;
using System.IO;
using System.Text.Json;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;

namespace ToolboxTech;

public partial class MainWindow : Window
{
    private readonly WorkerClient _worker = new();
    private readonly bool _recipeRequested = Environment.GetCommandLineArgs().Skip(1).SequenceEqual(new[] {"--recette-sauvegarde"},StringComparer.Ordinal);
    private bool _ready, _busy, _initialized, _localRecipe;
    private ToolDef? _selected;
    private JsonElement? _last, _session;
    private readonly Queue<string> _lines = new();

    public MainWindow()
    {
        InitializeComponent();

        // Adapter la fenêtre à la zone utile de l'écran principal.
        var workArea = SystemParameters.WorkArea;
        double availableWidth = Math.Max(1, workArea.Width - 24);
        double availableHeight = Math.Max(1, workArea.Height - 24);

        MinWidth = Math.Min(MinWidth, availableWidth);
        MinHeight = Math.Min(MinHeight, availableHeight);
        Width = Math.Min(Width, availableWidth);
        Height = Math.Min(Height, availableHeight);
        NavList.ItemsSource = Catalog.Categories;
        NavList.SelectedIndex = 1;
        _initialized = true;
        Filter();
    }

    private async void Window_Loaded(object sender, RoutedEventArgs e) => await ConnectAsync();
    private async void Retry_Click(object sender,RoutedEventArgs e) => await ConnectAsync();

    private async Task ConnectAsync()
    {
        if (_busy || _ready) return;
        _busy = true;
        ModeText.Text = "INITIALISATION";
        ModeText.Foreground = Brushes.Khaki;
        SetFooter("[INITIALISATION] Vérification du moteur",Brushes.Khaki);
        RefreshAction();
        try
        {
            _session = await _worker.StartAsync(_recipeRequested, () =>
                MessageBox.Show(this,
                    "Toutes les stratégies PowerShell sont Undefined (Restricted par défaut).\n\n"+
                    "Autoriser RemoteSigned uniquement pour le processus du moteur, le temps de cette session de recette ?\n"+
                    "Aucune stratégie permanente ne sera modifiée. Les scripts Internet non signés peuvent être refusés.\n"+
                    "Accepter uniquement sur un poste autorisé par le SI et après vérification de la provenance.",
                    "Démarrage ponctuel du moteur",MessageBoxButton.YesNo,MessageBoxImage.Question,MessageBoxResult.No)==MessageBoxResult.Yes);
            _ready = true;
            _localRecipe = _session.Value.TryGetProperty("LocalRecipe",out var local) && local.ValueKind==JsonValueKind.True;
            ModeText.Text = _localRecipe ? "RECETTE LOCALE" : "SESSION STANDARD";
            ModeText.Foreground = Brushes.LawnGreen;
            // A reconnection creates a distinct session; never present prior results as current.
            _last = null; _lines.Clear();
            LastStatus.Text = "Aucune action journalisée.";
            AccountText.Text = WorkerClient.Value(_session.Value,"Computer") + " / " + WorkerClient.Value(_session.Value,"User");
            SessionLog.Clear();
            AddLog("Moteur " + WorkerClient.Value(_session.Value,"EngineVersion") + " prêt.");
            SetFooter("[PRÊT] Cible : compte exécutant",Brushes.LawnGreen);
            Filter();
        }
        catch (Exception ex)
        {
            _ready = false;
            _localRecipe = false;
            Filter();
            ModeText.Text = "MOTEUR NON DISPONIBLE";
            ModeText.Foreground = Brushes.Orange;
            AccountText.Text = "Aucun outil exécuté.";
            SetFooter("[BLOQUÉ] Démarrage refusé",Brushes.Orange);
            AddLog(ex is OperationCanceledException ? "Délai de démarrage dépassé." : ex.Message);
            MessageBox.Show(this, "Aucune action lancée.\n\n"+ex.Message+
                "\n\nConsulter README.md. Ne pas contourner les stratégies du SI.", "Moteur PowerShell", MessageBoxButton.OK, MessageBoxImage.Warning);
        }
        finally { _busy = false; RefreshAction(); }
    }

    private void Nav_Changed(object sender, SelectionChangedEventArgs e) { if (_initialized) Filter(); }
    private void Search_Changed(object sender, TextChangedEventArgs e) { if (_initialized) Filter(); }
    private void Clear_Click(object sender,RoutedEventArgs e) { SearchBox.Clear(); SearchBox.Focus(); }
    private void Filter()
    {
        if (!_initialized) return;
        var category = NavList.SelectedItem as CategoryDef ?? Catalog.Categories[0];
        string query = SearchBox.Text.Trim();
        string? prev = _selected?.Id;
        var items = Catalog.Tools.Where(t => (category.Id == "all" || t.Category == category.Id)
            && (query.Length == 0 || (t.Title+" "+t.Description+" "+t.Badge).Contains(query,StringComparison.CurrentCultureIgnoreCase))).ToArray();
        SectionText.Text = ">> "+category.Heading;
        CountText.Text = _ready ? $"{items.Length} outil(s) · {items.Count(CanUse)} disponible(s)" : $"{items.Length} outil(s) · moteur en attente";
        ToolList.ItemsSource = items;
        ToolList.SelectedItem = items.FirstOrDefault(x=>x.Id==prev) ?? items.FirstOrDefault();
        _selected = ToolList.SelectedItem as ToolDef;
        RefreshAction();
    }
    private void Tool_Changed(object sender, SelectionChangedEventArgs e)
    {
        if (!_initialized) return;
        _selected = ToolList.SelectedItem as ToolDef;
        RefreshAction();
    }
    private bool CanUse(ToolDef t) => _ready && t.Enabled && (!t.Id.StartsWith("backup.",StringComparison.Ordinal) || _localRecipe);
    private void RefreshAction()
    {
        if (!_initialized) return;
        var t = _selected;
        ActionTitle.Text = t?.Title ?? "Aucune action";
        ActionDescription.Text = t?.Description ?? "Aucun outil ne correspond à la recherche.";
        ActionBadge.Text = t?.Badge ?? "";
        ActionBadge.Foreground = t?.BadgeColor ?? Brushes.Gray;
        TcpFields.Visibility = t?.Id == "network.tcp" ? Visibility.Visible : Visibility.Collapsed;
        WifiFields.Visibility = t?.Id == "network.wifi.profile" ? Visibility.Visible : Visibility.Collapsed;
        RetryButton.Visibility = !_ready && !_busy ? Visibility.Visible : Visibility.Collapsed;
        BackupFields.Visibility = t?.Id is "backup.sim" or "backup.copy" or "backup.verify" or "backup.restore" ? Visibility.Visible : Visibility.Collapsed;
        BackupSourceFields.Visibility = t?.Id is "backup.verify" or "backup.restore" ? Visibility.Visible : Visibility.Collapsed;
        RunButton.IsEnabled = _ready && !_busy && t is not null && CanUse(t);
        RunButton.Content = _busy ? "Contrôle en cours..." : t is {Enabled:false} ? "Indisponible" : "Ouvrir et exécuter";
        ActionNote.Text = t?.Note ?? "";
        if (!_ready && t is {Enabled:true}) ActionNote.Text += "\nMoteur non initialisé.";
        if (t?.Id.StartsWith("backup.",StringComparison.Ordinal)==true && !_localRecipe)
        { ActionNote.Text += "\nRéservé au PC local de test (Lancer-Recette.cmd)."; RunButton.Content="Recette inactive"; }
        LastButton.IsEnabled = _last.HasValue;
    }

    private async void Run_Click(object sender,RoutedEventArgs e)
    {
        var tool = _selected;
        if (!_ready || _busy || tool is null || !CanUse(tool)) return;
        string host = "", port = "", source="";
        bool confirmed = false;
        if (tool.Id == "network.tcp")
        {
            host=HostBox.Text.Trim(); port=PortBox.Text.Trim();
            if (string.IsNullOrWhiteSpace(host) || port.Length is <1 or >5 ||
                port.Any(c=>c<'0'||c>'9') || !int.TryParse(port,out int number) || number<1 || number>65535)
            {
                MessageBox.Show(this,"Saisir une IP ou un nom DNS et un port de 1 à 65535.","Paramètres invalides",MessageBoxButton.OK,MessageBoxImage.Warning);
                return;
            }
            confirmed=MessageBox.Show(this,$"Tester une seule connexion TCP vers :\n{host}:{port}\n\nCette cible est-elle autorisée ?",
                "Confirmation réseau",MessageBoxButton.YesNo,MessageBoxImage.Question,MessageBoxResult.No)==MessageBoxResult.Yes;
            if (!confirmed) { AddLog("CANCELLED · Test TCP"); return; }
        }
        if (tool.Id == "network.wifi.profile")
        {
            host=WifiProfileBox.Text.Trim();
            if (string.IsNullOrWhiteSpace(host) || host.Length>128 ||
                !System.Text.RegularExpressions.Regex.IsMatch(host,@"\A[\p{L}\p{N} _.-]+\z"))
            {
                MessageBox.Show(this,"Saisir le nom exact du profil Wi-Fi (lettres, chiffres, espaces, points, tirets et underscores).","Profil invalide",MessageBoxButton.OK,MessageBoxImage.Warning);
                return;
            }
        }
        if (tool.Id.StartsWith("backup.",StringComparison.Ordinal) && tool.Id!="backup.plan")
        {
            host=BackupDestBox.Text.Trim();
            source=tool.Id is "backup.verify" or "backup.restore" ? BackupSourceBox.Text.Trim() : "";
            if (host.Length==0 || ((tool.Id is "backup.verify" or "backup.restore") && source.Length==0))
            {
                MessageBox.Show(this,"Indiquer les dossiers locaux existants demandés.","Chemin manquant",MessageBoxButton.OK,MessageBoxImage.Warning);
                return;
            }
            if (tool.Id is "backup.copy" or "backup.restore")
            {
                confirmed=MessageBox.Show(this,"Confirmez-vous que ce compte et ces dossiers servent uniquement à la recette avec des données factices, et que la destination est privée et autorisée ?\n\nLimite : 256 Mio et 2 000 fichiers. La confirmation finale du périmètre sera demandée ensuite.",
                    "Recette locale — données factices",MessageBoxButton.YesNo,MessageBoxImage.Warning,MessageBoxResult.No)==MessageBoxResult.Yes;
                if (!confirmed) {AddLog("CANCELLED · Recette non autorisée");return;}
            }
        }
        if (tool.Id.StartsWith("reports.",StringComparison.Ordinal))
        {
            confirmed=MessageBox.Show(this,"Exporter un rapport local pseudonymisé (non anonymisé) de cette session ?\nVérifier avant tout partage.",
                "Confirmation export",MessageBoxButton.YesNo,MessageBoxImage.Question,MessageBoxResult.No)==MessageBoxResult.Yes;
            if (!confirmed) { AddLog("CANCELLED · Export"); return; }
        }
        _busy=true; RefreshAction();
        SetFooter("[EN COURS] "+tool.Title,Brushes.Khaki);
        try
        {
            var result=await _worker.RunAsync(tool.Id,host,port,confirmed,source,ConfirmEngineAction);
            _last=result;
            string status=WorkerClient.Value(result,"Status");
            bool loggingFailed=WorkerClient.Value(result,"LoggingFailed").Equals("true",StringComparison.OrdinalIgnoreCase);
            string summary=WorkerClient.Value(result,"Summary");
            LastStatus.Text=$"[{status}] {tool.Title}\n{summary}";
            if (loggingFailed) LastStatus.Text+="\nATTENTION : journalisation incomplète.";
            AddLog($"[{status}] {tool.Title} ({WorkerClient.Value(result,"DurationMs")} ms)");
            if (!string.IsNullOrEmpty(WorkerClient.Value(result,"ReportPath"))) AddLog("Rapport créé — voir Dernier résultat.");
            if (loggingFailed) AddLog("WARNING · Journal incomplet");
            SetFooter($"[{status}] "+tool.Title+(loggingFailed?" · Journal incomplet":""),loggingFailed?Brushes.Khaki:status switch
            {
                "OK"=>Brushes.LawnGreen, "ERROR"=>Brushes.OrangeRed,
                "WARNING"=>Brushes.Khaki, _=>Brushes.LightSlateGray
            });
        }
        catch(Exception ex)
        {
            _ready=false;
            _localRecipe=false;
            Filter();
            ModeText.Text="MOTEUR HORS LIGNE";
            ModeText.Foreground=Brushes.Orange;
            string msg=ex is OperationCanceledException ? "Délai dépassé. Moteur arrêté ; état du dernier contrôle non confirmé." : ex.Message;
            LastStatus.Text=msg;
            AddLog("[ERROR] "+msg);
            SetFooter("[HORS LIGNE] Reconnecter le moteur",Brushes.OrangeRed);
        }
        finally { _busy=false; RefreshAction(); }
    }

    private (bool Accepted,string Phrase) ConfirmEngineAction(JsonElement prompt)
    {
        string title=WorkerClient.Value(prompt,"Title");
        string scope=WorkerClient.Value(prompt,"Scope");
        string notes=prompt.GetProperty("Consequences").ValueKind==JsonValueKind.Array
            ? string.Join("\n",prompt.GetProperty("Consequences").EnumerateArray().Select(i=>i.GetString())):"";
        if (MessageBox.Show(this,title+"\n\n"+scope+"\n"+notes+"\n\nConfirmer cette opération ?",
            "Confirmation du moteur",MessageBoxButton.YesNo,MessageBoxImage.Warning,MessageBoxResult.No)!=MessageBoxResult.Yes)
            return (false,"");
        if (!prompt.GetProperty("Double").GetBoolean()) return (true,"");
        string phrase=WorkerClient.Value(prompt,"Phrase");
        var panel=new StackPanel{Margin=new Thickness(16)};
        panel.Children.Add(new TextBlock{Text="Taper exactement : "+phrase,TextWrapping=TextWrapping.Wrap,Foreground=Brushes.Khaki});
        var input=new TextBox{Margin=new Thickness(0,12,0,12),MaxLength=32};
        panel.Children.Add(input);
        var ok=new Button{Content="Confirmer",IsEnabled=false};
        var cancel=new Button{Content="Annuler",IsCancel=true,Margin=new Thickness(0,6,0,0)};
        panel.Children.Add(ok);panel.Children.Add(cancel);
        var dialog=new Window{Owner=this,Title="Deuxième confirmation",Width=390,SizeToContent=SizeToContent.Height,ResizeMode=ResizeMode.NoResize,
            WindowStartupLocation=WindowStartupLocation.CenterOwner,Background=(Brush)FindResource("BackgroundBrush"),Content=panel};
        input.TextChanged+=(_,_)=>ok.IsEnabled=input.Text==phrase;
        ok.Click+=(_,_)=>{if(input.Text==phrase)dialog.DialogResult=true;};
        dialog.Loaded+=(_,_)=>input.Focus();
        bool accepted=dialog.ShowDialog()==true && input.Text==phrase;
        return (accepted,accepted?input.Text:"");
    }

    private void Last_Click(object sender,RoutedEventArgs e)
    {
        if (!_last.HasValue) return;
        string details=JsonSerializer.Serialize(_last.Value,new JsonSerializerOptions{WriteIndented=true,Encoder=System.Text.Encodings.Web.JavaScriptEncoder.UnsafeRelaxedJsonEscaping});
        var box=new TextBox{Text=details,IsReadOnly=true,TextWrapping=TextWrapping.Wrap,AcceptsReturn=true,
                VerticalScrollBarVisibility=ScrollBarVisibility.Auto,HorizontalScrollBarVisibility=ScrollBarVisibility.Disabled,Margin=new Thickness(0,12,0,10)};
        var panel=new DockPanel{Margin=new Thickness(16)};
        var note=new TextBlock{Text="Détails locaux : peuvent contenir des informations identifiantes. Ne pas partager sans relecture.",TextWrapping=TextWrapping.Wrap,Foreground=Brushes.Khaki};
        DockPanel.SetDock(note,Dock.Top); panel.Children.Add(note);
        var close=new Button {Content="Fermer"}; DockPanel.SetDock(close,Dock.Bottom); panel.Children.Add(close);
        panel.Children.Add(box);
        var dialog=new Window {Owner=this,Title="Dernier résultat — lecture locale",Width=800,Height=580,
            WindowStartupLocation=WindowStartupLocation.CenterOwner,Background=(Brush)FindResource("BackgroundBrush"),Content=panel};
        close.Click+=(_,_)=>dialog.Close();
        dialog.ShowDialog();
    }
    private void Settings_Click(object sender,RoutedEventArgs e)
    {
        string session=_session.HasValue? WorkerClient.Value(_session.Value,"SessionPath"):"Non initialisée";
        string reports=_session.HasValue? WorkerClient.Value(_session.Value,"ReportFolder"):"Non initialisés";
        MessageBox.Show(this,"Mode : standard, aucun changement de privilège.\nMoteur : RC4a / Windows PowerShell 5.1.\n"+
            $"Session : {session}\nRapports : {reports}\n\nStratégie : {_worker.PolicySummary}\n\nParamètres du moteur figés par empreinte.\nSauvegarde : "+(_localRecipe?"recette locale":"inactive")+".",
            "Paramètres de session",MessageBoxButton.OK,MessageBoxImage.Information);
    }
    private void AddLog(string message)
    {
        _lines.Enqueue(DateTime.Now.ToString("HH:mm:ss")+" "+message);
        while(_lines.Count>80) _lines.Dequeue();
        SessionLog.Text=string.Join(Environment.NewLine,_lines);
        SessionLog.ScrollToEnd();
    }
    private void SetFooter(string message,Brush color) { FooterText.Text=message; FooterText.Foreground=color; }
    private void Exit_Click(object sender,RoutedEventArgs e) => Close();
    private void Window_Closing(object? sender,CancelEventArgs e)
    {
        if (_busy)
        {
            e.Cancel=true;
            MessageBox.Show(this,"Attendre la fin du contrôle en cours.","Contrôle en cours",MessageBoxButton.OK,MessageBoxImage.Information);
            return;
        }
        _worker.Dispose();
    }
    private void Window_KeyDown(object sender,KeyEventArgs e)
    {
        if ((Keyboard.Modifiers & ModifierKeys.Control)!=0 && e.Key==Key.F) {SearchBox.Focus();SearchBox.SelectAll();e.Handled=true;return;}
        if (Keyboard.FocusedElement is TextBox || Keyboard.Modifiers!=ModifierKeys.None) return;
        int n=(int)e.Key-(int)Key.D0;
        if(n<1||n>9) n=(int)e.Key-(int)Key.NumPad0;
        if(n is >=1 and <=9) {NavList.SelectedIndex=n;e.Handled=true;}
        else if(e.Key==Key.R) {NavList.SelectedIndex=10;e.Handled=true;}
    }
}
