namespace Civ13.Launcher.WebPanel;

// Civ13.exe --web-panel [--root <folder>]            run the phone panel until Ctrl+C
// Civ13.exe --web-panel --pair [--root <folder>]     open a 5 minute pairing code for a new phone
// Civ13.exe --web-panel --devices [--root <folder>]  list paired phones
// Civ13.exe --web-panel --revoke <id> [--root ...]   remove a paired phone at once
// Civ13.exe --web-panel --operator <id> on|off       give or take a phone's operator page (reads in the worlds)
// Civ13.exe --web-panel --verbs                      list the admin verbs operator phones may run
// Civ13.exe --web-panel --verb add <name> [target|number|text ...]   let operator phones run an admin verb
// Civ13.exe --web-panel --verb remove <name>         take it off the list
// Everyday actions only (PanelCatalog); destructive ones stay in the launcher window. Stopping the panel never
// stops a server, though an update or bot restart the panel itself is running may be cut short.
public static class PanelCommand {
    public const string Option = "--web-panel";

    public static (string Action, string? Id, string? Root) Parse(string[] args) => Parse(args, out _);

    public static (string Action, string? Id, string? Root) Parse(string[] args, out bool on) => Parse(args, out on, out _);

    public static (string Action, string? Id, string? Root) Parse(string[] args, out bool on, out List<string> kinds) {
        kinds = [];
        if (args.Length == 0 || args[0] != Option) throw new ArgumentException("Not a --web-panel command.");
        string action = "run";
        string? id = null, root = null;
        on = false;
        for (var index = 1; index < args.Length; index++) {
            var arg = args[index];
            if (action == "run" && arg is "--pair" or "--devices" or "--verbs") action = arg[2..];
            else if (action == "run" && arg == "--verb" && index + 2 < args.Length && args[index + 1] is "add" or "remove") {
                action = "verb-" + args[++index]; id = args[++index];
                while (action == "verb-add" && index + 1 < args.Length && PanelVerbs.Kinds.Contains(args[index + 1])) kinds.Add(args[++index]);
            }
            else if (action == "run" && arg == "--revoke" && index + 1 < args.Length) { action = "revoke"; id = args[++index]; }
            else if (action == "run" && arg == "--operator" && index + 2 < args.Length && args[index + 2] is "on" or "off") {
                action = "operator"; id = args[++index]; on = args[++index] == "on";
            }
            else if (arg == "--root" && root == null && index + 1 < args.Length) {
                root = args[++index];
                if (!Path.IsPathFullyQualified(root)) throw new ArgumentException("--root takes an absolute folder.");
            } else throw new ArgumentException("--web-panel takes one of --pair, --devices, --revoke <id>, --operator <id> on|off, --verbs or --verb add|remove <name> [target|number|text ...], and --root <absolute folder>.");
        }
        return (action, id, root);
    }

    public static async Task<int> Run(string[] args, TextWriter output, CancellationToken cancel) {
        var (action, id, explicitRoot) = Parse(args, out var on, out var kinds);
        var root = explicitRoot ?? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Civ13");
        var settings = PanelSettings.Load(root);
        var stateDir = PanelSettings.StateDir(root);
        if (settings == null && action is not ("devices" or "revoke" or "operator" or "verbs" or "verb-add" or "verb-remove")) {
            output.WriteLine($"Web panel: {PanelSettings.FileName} in {root} turns it off. Delete the file (or set \"enabled\": true) to turn it on.");
            return 2;
        }
        if (settings is { Homes.Count: 0 } && action is not ("devices" or "revoke" or "operator" or "verbs" or "verb-add" or "verb-remove")) {
            output.WriteLine("Web panel: this PC is not on a home network now (no Wi-Fi or Ethernet adapter with a private address and a router).");
            return 2;
        }
        switch (action) {
            case "pair": {
                var (_, authority, created) = PanelCertificates.Ensure(stateDir, settings!.Addresses, DateTimeOffset.UtcNow);
                var code = PanelDevices.StartPairing(stateDir, DateTimeOffset.UtcNow);
                output.WriteLine("Pairing code (5 minutes, 5 tries): " + code[..4] + " " + code[4..]);
                output.WriteLine("On the phone, on the home Wi-Fi, with the panel running:");
                output.WriteLine("  1. First time only" + (created ? " (or after the panel made a new certificate)" : "") + ": open " + settings.CertificateAddress
                    + " and install the certificate it downloads as a trusted certificate authority.");
                output.WriteLine("     iPhone: Settings > Profile Downloaded > Install, then Settings > General > About > Certificate Trust Settings > turn it on.");
                output.WriteLine("     Android: Settings > Security > Encryption & credentials > Install a certificate > CA certificate.");
                output.WriteLine("     Its SHA-256 fingerprint: " + PanelCertificates.Fingerprint(authority));
                output.WriteLine("  2. Open " + settings.Origin + " and enter the code.");
                foreach (var other in settings.Origins.Skip(1)) output.WriteLine("     (On another home network of this PC: " + other + ")");
                return 0;
            }
            case "devices": {
                var devices = PanelDevices.List(stateDir);
                if (devices.Count == 0) output.WriteLine("No paired phones.");
                foreach (var device in devices) output.WriteLine($"{device.Id}  {device.Name}  paired {device.Paired.LocalDateTime:g}{(device.Operator ? "  operator" : "")}");
                return 0;
            }
            case "operator":
                if (PanelDevices.SetOperator(stateDir, id!, on)) {
                    output.WriteLine(on ? id + " can use the operator page now (reads players, objects and values in the worlds)." : id + " no longer has the operator page.");
                    return 0;
                }
                output.WriteLine("No paired phone has the id " + id + " (see --web-panel --devices).");
                return 1;
            case "verbs": {
                var verbs = PanelVerbs.List(stateDir);
                if (verbs.Count == 0) output.WriteLine("Operator phones may run no admin verbs.");
                foreach (var verb in verbs) output.WriteLine(verb.Verb + (verb.Args.Count > 0 ? " " + string.Join(" ", verb.Args) : "") + "  (" + verb.Label + ")");
                return 0;
            }
            case "verb-add":
                if (PanelVerbs.Add(stateDir, id!, kinds) is { } refused) { output.WriteLine(refused); return 1; }
                output.WriteLine("Operator phones may run " + id + " now, where the world offers it to the phone panel. Each run asks for a confirm on the phone.");
                return 0;
            case "verb-remove":
                if (PanelVerbs.Remove(stateDir, id!)) { output.WriteLine(id + " is off the phone's list."); return 0; }
                output.WriteLine(id + " is not on the phone's list (see --web-panel --verbs).");
                return 1;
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
        var (pictures, picturesLine) = ViewRender.RenderService.StartFor(root, host, output);
        using var picturesOwner = pictures;
        if (host.Control.Group != null) output.WriteLine(picturesLine);
        var (certificate, authorityDer, made) = PanelCertificates.Ensure(stateDir, settings!.Addresses, DateTimeOffset.UtcNow);
        using (certificate) {
            var backend = new PanelBackend(host, stateDir, log: output,
                draw: (pictures?.Renderer ?? new ViewRender.ViewRenderer(root, host.GameDirectory)).Render);
            var server = new PanelServer(settings, stateDir, certificate, authorityDer, backend, log: output);
            output.WriteLine("Web panel on " + string.Join(", ", settings.Origins) + " (" + settings.Describe + "). Ctrl+C stops it; servers keep running.");
            if (made) output.WriteLine("A new panel certificate was made. Phones must install the new one (run --web-panel --pair for the steps).");
            output.WriteLine("If Windows asks whether Civ13 may use the network, allow private networks. Or once, from an administrator prompt:");
            output.WriteLine("  " + settings.FirewallCommand);
            output.WriteLine("Pair a phone: Civ13.exe --web-panel --pair (in another window).");
            await Task.WhenAll(server.Run(cancel), server.Follow(() => PanelSettings.Load(root), cancel));
        }
        return 0;
    }
}
