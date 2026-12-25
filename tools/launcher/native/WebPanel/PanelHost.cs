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
    private volatile CancellationTokenSource? stop;
    private volatile Task? running;
    private volatile PanelServer? server;
    private volatile PanelSettings? settings;
    private volatile string? problem;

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
    public string? Problem { get => problem; private set => problem = value; }

    // On unless web-panel.json turns it off (a broken file counts as on, so Start reports what is wrong with it).
    public static bool Configured(string root) {
        try { return PanelSettings.Enabled(root); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or InvalidDataException or System.Text.Json.JsonException) { return true; }
    }

    // Starts the panel; returns false with Problem set when it cannot.
    public bool Start() {
        if (Running) return true;
        System.Security.Cryptography.X509Certificates.X509Certificate2? certificate = null;
        CancellationTokenSource? startedStop = null;
        PanelServer? made = null;
        var handedOff = false;
        try {
            var loaded = PanelSettings.Load(root);
            settings = loaded;
            if (loaded == null) { Problem = $"Off: {PanelSettings.FileName} turns it off."; return false; }
            if (host.Control == null) { Problem = "Off: host.json has no server control."; return false; }
            if (loaded.Homes.Count == 0) {
                Problem = "Not started: this PC is not on a home network now (no Wi-Fi or Ethernet adapter with a private address and a router).";
                return false;
            }
            (certificate, var authority, _) = PanelCertificates.Ensure(StateDir, loaded.Addresses, DateTimeOffset.UtcNow);
            var backend = new PanelBackend(host, StateDir, log: log, draw: renderer.Render);
            made = new PanelServer(loaded, StateDir, certificate, authority, backend, log: log);
            startedStop = new CancellationTokenSource();
            var token = startedStop.Token;
            // Run binds both ports before its first await, so a port already in use fails here, not later.
            var task = made.Run(token);
            if (task.IsFaulted) task.GetAwaiter().GetResult();
            var certToDispose = certificate;
            var serverToDispose = made;
            server = made;
            stop = startedStop;
            running = task.ContinueWith(done => {
                serverToDispose.DisposeOwnedCertificates();
                certToDispose.Dispose();
                if (done.IsFaulted) Problem = "Stopped: " + done.Exception!.GetBaseException().Message;
            }, TaskScheduler.Default);
            handedOff = true;
            _ = made.Follow(() => PanelSettings.Load(root), token);
            Problem = null;
            return true;
        } catch (SocketException e) when (e.SocketErrorCode == SocketError.AddressAlreadyInUse) {
            Problem = "Not started here: the port is already in use (is Civ13.exe --web-panel running in a console?).";
        } catch (SocketException e) when (e.SocketErrorCode == SocketError.AddressNotAvailable) {
            Problem = $"Not started: this PC does not have the address {Settings?.Primary?.Bind} now. Check web-panel.json against ipconfig.";
        } catch (Exception e) when (e is IOException or InvalidDataException or System.Text.Json.JsonException or UnauthorizedAccessException
                or System.Security.Cryptography.CryptographicException or SocketException) {
            Problem = "Not started: " + e.Message;
        } finally {
            if (!handedOff) {
                made?.DisposeOwnedCertificates();
                startedStop?.Dispose();
                certificate?.Dispose();
            }
        }
        return false;
    }

    public void Stop() {
        var currentStop = stop;
        var currentRun = running;
        currentStop?.Cancel();
        try { currentRun?.Wait(TimeSpan.FromSeconds(5)); } catch (AggregateException) { }
        currentStop?.Dispose();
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
