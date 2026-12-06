using System.Net.Sockets;

namespace Civ13.Launcher.WebPanel;

// The phone panel inside a running launcher (the window), for the Host tab's "Phone panel" controls. The window starts
// it when web-panel.json exists and host.json has server control; a panel already running elsewhere on the same
// port (Civ13.exe --web-panel in a console) is reported, not fought over.
public sealed record PanelPairing(string Code, string Origin, string CertificateAddress, string Fingerprint, bool NewCertificate);

public sealed class PanelHost : IDisposable {
    private readonly string root;
    private readonly HostProfile host;
    private readonly TextWriter? log;
    private CancellationTokenSource? stop;
    private Task? running;

    public PanelHost(string root, HostProfile host, TextWriter? log = null) {
        this.root = root;
        this.host = host;
        this.log = log;
    }

    public PanelSettings? Settings { get; private set; }
    public string StateDir => PanelSettings.StateDir(root);
    public bool Running => running is { IsCompleted: false };
    // Why the panel is not running, in plain words; null while it runs.
    public string? Problem { get; private set; }

    public static bool Configured(string root) => File.Exists(Path.Combine(root, PanelSettings.FileName));

    // Starts the panel; returns false with Problem set when it cannot.
    public bool Start() {
        if (Running) return true;
        try {
            Settings = PanelSettings.Load(root);
            if (Settings == null) { Problem = $"Off: there is no {PanelSettings.FileName} in the launcher folder."; return false; }
            if (host.Control == null) { Problem = "Off: host.json has no server control."; return false; }
            var (certificate, authority, _) = PanelCertificates.Ensure(StateDir, Settings.Bind, DateTimeOffset.UtcNow);
            var backend = new PanelBackend(host, StateDir, log: log);
            var server = new PanelServer(Settings, StateDir, certificate, authority, backend, log: log);
            stop = new CancellationTokenSource();
            var token = stop.Token;
            // Run binds both ports before its first await, so a port already in use fails here, not later.
            running = server.Run(token);
            if (running.IsFaulted) running.GetAwaiter().GetResult();
            running = running.ContinueWith(task => {
                certificate.Dispose();
                if (task.IsFaulted) Problem = "Stopped: " + task.Exception!.GetBaseException().Message;
            }, TaskScheduler.Default);
            Problem = null;
            return true;
        } catch (SocketException e) when (e.SocketErrorCode == SocketError.AddressAlreadyInUse) {
            Problem = "Not started here: the port is already in use (is Civ13.exe --web-panel running in a console?).";
        } catch (SocketException e) when (e.SocketErrorCode == SocketError.AddressNotAvailable) {
            Problem = $"Not started: this PC does not have the address {Settings?.Bind} now. Check web-panel.json against ipconfig.";
        } catch (Exception e) when (e is IOException or InvalidDataException or System.Text.Json.JsonException or UnauthorizedAccessException
                or System.Security.Cryptography.CryptographicException or SocketException) {
            Problem = "Not started: " + e.Message;
        }
        return false;
    }

    public void Stop() {
        stop?.Cancel();
        try { running?.Wait(TimeSpan.FromSeconds(5)); } catch (AggregateException) { }
        stop?.Dispose();
        stop = null;
        running = null;
        Problem = "Stopped.";
    }

    // Opens a pairing code (5 minutes, 5 tries) and returns what the phone needs.
    public PanelPairing Pair() {
        var settings = Settings ?? PanelSettings.Load(root) ?? throw new InvalidDataException($"There is no {PanelSettings.FileName} in the launcher folder.");
        var (certificate, authority, created) = PanelCertificates.Ensure(StateDir, settings.Bind, DateTimeOffset.UtcNow);
        certificate.Dispose();
        var code = PanelDevices.StartPairing(StateDir, DateTimeOffset.UtcNow);
        return new PanelPairing(code, settings.Origin, settings.CertificateAddress, PanelCertificates.Fingerprint(authority), created);
    }

    public IReadOnlyList<PanelDevice> Devices() => PanelDevices.List(StateDir);
    public bool Revoke(string id) => PanelDevices.Revoke(StateDir, id);

    // The firewall rule the operator runs once from an administrator prompt.
    public string? FirewallCommand => Settings is { } settings
        ? $"netsh advfirewall firewall add rule name=\"Civ13 launcher panel\" dir=in action=allow protocol=TCP localport={settings.Port}-{settings.SetupPort} remoteip={settings.Network}/{settings.PrefixLength} profile=private"
        : null;

    public void Dispose() => Stop();
}
