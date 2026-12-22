using System.Net.Sockets;

namespace Civ13.Launcher.WebPanel;

// The phone panel inside a running launcher (the window), for the Host tab's "Phone panel" controls. The window starts
// it when host.json has server control, unless web-panel.json turns it off; a panel already running elsewhere on the same
// port (Civ13.exe --web-panel in a console) is reported, not fought over.
public sealed record PanelPairing(string Code, string Origin, string CertificateAddress, string Fingerprint, bool NewCertificate);

public sealed class PanelHost : IDisposable {
    private readonly string root;
    private readonly HostProfile host;
    private readonly TextWriter? log;
    private CancellationTokenSource? stop;
    private Task? running;
    private PanelServer? server;
    private PanelSettings? settings;

    private readonly ViewRender.ViewRenderer renderer;

    // renderer: the launcher's view renderer (shared with the bot's picture service); a new one when not given.
    public PanelHost(string root, HostProfile host, TextWriter? log = null, ViewRender.ViewRenderer? renderer = null) {
        this.root = root;
        this.host = host;
        this.log = log;
        this.renderer = renderer ?? new ViewRender.ViewRenderer(root, host.GameDirectory);
    }

    // The homes it answers on now (they follow the adapters while it runs).
    public PanelSettings? Settings => server?.Settings ?? settings;
    public string StateDir => PanelSettings.StateDir(root);
    public bool Running => running is { IsCompleted: false };
    // Why the panel is not running, in plain words; null while it runs.
    public string? Problem { get; private set; }

    // On unless web-panel.json turns it off (a broken file counts as on, so Start reports what is wrong with it).
    public static bool Configured(string root) {
        try { return PanelSettings.Enabled(root); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or InvalidDataException or System.Text.Json.JsonException) { return true; }
    }

    // Starts the panel; returns false with Problem set when it cannot.
    public bool Start() {
        if (Running) return true;
        try {
            settings = PanelSettings.Load(root);
            if (settings == null) { Problem = $"Off: {PanelSettings.FileName} turns it off."; return false; }
            if (host.Control == null) { Problem = "Off: host.json has no server control."; return false; }
            if (settings.Homes.Count == 0) {
                Problem = "Not started: this PC is not on a home network now (no Wi-Fi or Ethernet adapter with a private address and a router).";
                return false;
            }
            var (certificate, authority, _) = PanelCertificates.Ensure(StateDir, settings.Addresses, DateTimeOffset.UtcNow);
            var backend = new PanelBackend(host, StateDir, log: log, draw: renderer.Render);
            var made = new PanelServer(settings, StateDir, certificate, authority, backend, log: log);
            stop = new CancellationTokenSource();
            var token = stop.Token;
            // Run binds both ports before its first await, so a port already in use fails here, not later.
            running = made.Run(token);
            if (running.IsFaulted) running.GetAwaiter().GetResult();
            server = made;
            _ = made.Follow(() => PanelSettings.Load(root), token);
            running = running.ContinueWith(task => {
                certificate.Dispose();
                if (task.IsFaulted) Problem = "Stopped: " + task.Exception!.GetBaseException().Message;
            }, TaskScheduler.Default);
            Problem = null;
            return true;
        } catch (SocketException e) when (e.SocketErrorCode == SocketError.AddressAlreadyInUse) {
            Problem = "Not started here: the port is already in use (is Civ13.exe --web-panel running in a console?).";
        } catch (SocketException e) when (e.SocketErrorCode == SocketError.AddressNotAvailable) {
            Problem = $"Not started: this PC does not have the address {Settings?.Primary?.Bind} now. Check web-panel.json against ipconfig.";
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
        server = null;
        Problem = "Stopped.";
    }

    // Opens a pairing code (5 minutes, 5 tries) and returns what the phone needs.
    public PanelPairing Pair() {
        var settings = Settings ?? PanelSettings.Load(root) ?? throw new InvalidDataException($"{PanelSettings.FileName} turns the panel off.");
        if (settings.Homes.Count == 0) throw new InvalidDataException("This PC is not on a home network now.");
        var (certificate, authority, created) = PanelCertificates.Ensure(StateDir, settings.Addresses, DateTimeOffset.UtcNow);
        certificate.Dispose();
        var code = PanelDevices.StartPairing(StateDir, DateTimeOffset.UtcNow);
        return new PanelPairing(code, settings.Origin, settings.CertificateAddress, PanelCertificates.Fingerprint(authority), created);
    }

    public IReadOnlyList<PanelDevice> Devices() => PanelDevices.List(StateDir);
    public bool Revoke(string id) => PanelDevices.Revoke(StateDir, id);
    public bool SetOperator(string id, bool on) => PanelDevices.SetOperator(StateDir, id, on);

    // The firewall rule the operator runs once from an administrator prompt.
    public string? FirewallCommand => Settings?.FirewallCommand;

    public void Dispose() => Stop();
}
