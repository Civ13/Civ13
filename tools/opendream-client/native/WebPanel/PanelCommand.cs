namespace Civ13.Launcher.WebPanel;

// Civ13.exe --web-panel [--root <folder>]            run the phone panel until Ctrl+C
// Civ13.exe --web-panel --pair [--root <folder>]     open a 5 minute pairing code for a new phone
// Civ13.exe --web-panel --devices [--root <folder>]  list paired phones
// Civ13.exe --web-panel --revoke <id> [--root ...]   remove a paired phone at once
// Everyday actions only (PanelCatalog); destructive ones stay in the launcher window. Stopping the panel never
// stops a server, though an update or bot restart the panel itself is running may be cut short.
public static class PanelCommand {
    public const string Option = "--web-panel";

    public static (string Action, string? Id, string? Root) Parse(string[] args) {
        if (args.Length == 0 || args[0] != Option) throw new ArgumentException("Not a --web-panel command.");
        string action = "run";
        string? id = null, root = null;
        for (var index = 1; index < args.Length; index++) {
            var arg = args[index];
            if (action == "run" && arg is "--pair" or "--devices") action = arg[2..];
            else if (action == "run" && arg == "--revoke" && index + 1 < args.Length) { action = "revoke"; id = args[++index]; }
            else if (arg == "--root" && root == null && index + 1 < args.Length) {
                root = args[++index];
                if (!Path.IsPathFullyQualified(root)) throw new ArgumentException("--root takes an absolute folder.");
            } else throw new ArgumentException("--web-panel takes one of --pair, --devices or --revoke <id>, and --root <absolute folder>.");
        }
        return (action, id, root);
    }

    public static async Task<int> Run(string[] args, TextWriter output, CancellationToken cancel) {
        var (action, id, explicitRoot) = Parse(args);
        var root = explicitRoot ?? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Civ13");
        var settings = PanelSettings.Load(root);
        if (settings == null) {
            output.WriteLine($"Web panel: no {PanelSettings.FileName} in {root}. It is off until you create one, for example:");
            output.WriteLine("  {\"schema\": 1, \"bind\": \"192.168.1.8\", \"lan_cidr\": \"192.168.1.0/24\", \"port\": 8443}");
            output.WriteLine("bind is this PC's home network address (ipconfig, IPv4 Address); lan_cidr is its home subnet.");
            return 2;
        }
        var stateDir = PanelSettings.StateDir(root);
        switch (action) {
            case "pair": {
                var (_, authority, created) = PanelCertificates.Ensure(stateDir, settings.Bind, DateTimeOffset.UtcNow);
                var code = PanelDevices.StartPairing(stateDir, DateTimeOffset.UtcNow);
                output.WriteLine("Pairing code (5 minutes, 5 tries): " + code[..4] + " " + code[4..]);
                output.WriteLine("On the phone, on the home Wi-Fi, with the panel running:");
                output.WriteLine("  1. First time only" + (created ? " (or after the panel made a new certificate)" : "") + ": open " + settings.CertificateAddress
                    + " and install the certificate it downloads as a trusted certificate authority.");
                output.WriteLine("     iPhone: Settings > Profile Downloaded > Install, then Settings > General > About > Certificate Trust Settings > turn it on.");
                output.WriteLine("     Android: Settings > Security > Encryption & credentials > Install a certificate > CA certificate.");
                output.WriteLine("     Its SHA-256 fingerprint: " + PanelCertificates.Fingerprint(authority));
                output.WriteLine("  2. Open " + settings.Origin + " and enter the code.");
                return 0;
            }
            case "devices": {
                var devices = PanelDevices.List(stateDir);
                if (devices.Count == 0) output.WriteLine("No paired phones.");
                foreach (var device in devices) output.WriteLine($"{device.Id}  {device.Name}  paired {device.Paired.LocalDateTime:g}");
                return 0;
            }
            case "revoke":
                if (PanelDevices.Revoke(stateDir, id!)) { output.WriteLine("Removed " + id + ". That phone is signed out now."); return 0; }
                output.WriteLine("No paired phone has the id " + id + " (see --web-panel --devices).");
                return 1;
        }
        var host = LocalHosting.Load(root);
        if (host?.Control == null) {
            output.WriteLine("Web panel: host.json in " + root + " has no server control, so there is nothing to show.");
            return 2;
        }
        var (certificate, authorityDer, made) = PanelCertificates.Ensure(stateDir, settings.Bind, DateTimeOffset.UtcNow);
        using (certificate) {
            var backend = new PanelBackend(host, stateDir, log: output);
            var server = new PanelServer(settings, stateDir, certificate, authorityDer, backend, log: output);
            output.WriteLine("Web panel on " + settings.Origin + " for " + settings.Network + "/" + settings.PrefixLength + ". Ctrl+C stops it; servers keep running.");
            if (made) output.WriteLine("A new panel certificate was made. Phones must install the new one (run --web-panel --pair for the steps).");
            output.WriteLine("Windows Firewall, once, from an administrator prompt:");
            output.WriteLine($"  netsh advfirewall firewall add rule name=\"Civ13 launcher panel\" dir=in action=allow protocol=TCP localport={settings.Port}-{settings.SetupPort} remoteip={settings.Network}/{settings.PrefixLength} profile=private");
            output.WriteLine("Pair a phone: Civ13.exe --web-panel --pair (in another window).");
            await server.Run(cancel);
        }
        return 0;
    }
}
