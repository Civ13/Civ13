using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Text.Json;

namespace Civ13.Launcher.WebPanel;

// One home network the panel answers on: this PC's private IPv4 address there and that network's subnet.
public sealed record PanelHome(IPAddress Bind, IPAddress Network, int PrefixLength) {
    // True for an IPv4 peer (or an IPv4-mapped IPv6 one) inside this home subnet.
    public bool Admits(IPAddress? peer) {
        if (peer == null) return false;
        if (peer.IsIPv4MappedToIPv6) peer = peer.MapToIPv4();
        return peer.AddressFamily == AddressFamily.InterNetwork && PanelSettings.Masked(peer, PrefixLength) == PanelSettings.ToUInt(Network);
    }

    public override string ToString() => $"{Bind} on {Network}/{PrefixLength}";
}

// The phone control panel's settings. Home Wi-Fi only (Val 2026-12-06): the panel answers only on this PC's private
// IPv4 addresses and admits only peers in the matching home subnet. No public, IPv6 or forwarded address is accepted.
//
// Val 2026-12-20: it needs no setup. Without <launcher root>\web-panel.json it is on, finds this PC's home networks by
// itself (every adapter that is up, has a private IPv4 address and a default gateway, so Wi-Fi and Ethernet but not
// the Hyper-V or WSL switches whose addresses change every boot) and listens on port 8443. The file is only for
// changing that:
//   {"schema": 1, "enabled": false}                                              panel off
//   {"schema": 1, "port": 9000}                                                  automatic, another port
//   {"schema": 1, "bind": "192.168.1.8", "lan_cidr": "192.168.1.0/24", "port": 8443}   one fixed address only
// The certificate download for pairing listens on port + 1 (plain HTTP, only while a pairing code is open).
public sealed record PanelSettings(IReadOnlyList<PanelHome> Homes, int Port, bool Automatic) {
    public const string FileName = "web-panel.json";
    public const string StateFolder = "web-panel";
    public const int DefaultPort = 8443;

    public PanelSettings(IPAddress bind, IPAddress network, int prefixLength, int port) : this([new PanelHome(bind, network, prefixLength)], port, false) { }

    public int SetupPort => Port + 1;
    // The address shown first (pairing, the Host tab): the first home found.
    public PanelHome? Primary => Homes.Count > 0 ? Homes[0] : null;
    public string Origin => Primary is { } home ? OriginOf(home) : "";
    public string CertificateAddress => Primary is { } home ? CertificateAddressOf(home) : "";
    public IEnumerable<string> Origins => Homes.Select(OriginOf);
    public IReadOnlyList<IPAddress> Addresses => [.. Homes.Select(home => home.Bind)];
    public string OriginOf(PanelHome home) => $"https://{home.Bind}:{Port}";
    public string CertificateAddressOf(PanelHome home) => $"http://{home.Bind}:{SetupPort}/ca.cer";
    public string Describe => Homes.Count == 0 ? "no home network" : string.Join(", ", Homes);

    // One Windows Firewall rule for every home network (netsh's LocalSubnet follows the adapters' own subnets).
    public string FirewallCommand =>
        $"netsh advfirewall firewall add rule name=\"Civ13 launcher panel\" dir=in action=allow protocol=TCP localport={Port}-{SetupPort} remoteip=localsubnet profile=private";

    public static string StateDir(string root) => Path.Combine(root, StateFolder);

    // False only when web-panel.json turns the panel off.
    public static bool Enabled(string root) {
        var path = Path.Combine(root, FileName);
        return !File.Exists(path) || Parse(File.ReadAllText(path)) != null;
    }

    // The settings now; null when web-panel.json turns the panel off. Automatic settings read the adapters each call.
    public static PanelSettings? Load(string root, Func<IEnumerable<PanelAdapter>>? adapters = null) {
        var path = Path.Combine(root, FileName);
        var settings = File.Exists(path) ? Parse(File.ReadAllText(path)) : new PanelSettings([], DefaultPort, true);
        return settings is { Automatic: true } ? settings with { Homes = Discover((adapters ?? Adapters)()) } : settings;
    }

    // Null when the file turns the panel off. Automatic settings come back with no homes; Load fills them in.
    public static PanelSettings? Parse(string text) {
        using var document = JsonDocument.Parse(text);
        var json = document.RootElement;
        if (json.ValueKind != JsonValueKind.Object) throw new InvalidDataException(FileName + " must be a JSON object.");
        foreach (var property in json.EnumerateObject())
            if (property.Name is not ("schema" or "enabled" or "bind" or "lan_cidr" or "port"))
                throw new InvalidDataException(FileName + " has an unknown setting: " + property.Name + ".");
        if (!json.TryGetProperty("schema", out var schema) || schema.ValueKind != JsonValueKind.Number || !schema.TryGetInt32(out var version) || version != 1)
            throw new InvalidDataException(FileName + " requires schema 1.");
        if (json.TryGetProperty("enabled", out var enabled)) {
            if (enabled.ValueKind is not (JsonValueKind.True or JsonValueKind.False)) throw new InvalidDataException(FileName + " enabled must be true or false.");
            if (enabled.ValueKind == JsonValueKind.False) return null;
        }
        var port = DefaultPort;
        if (json.TryGetProperty("port", out var portValue) && (portValue.ValueKind != JsonValueKind.Number || !portValue.TryGetInt32(out port) || port is < 1024 or > 65534))
            throw new InvalidDataException(FileName + " port must be 1024 through 65534 (the next port serves the pairing certificate).");
        var hasBind = json.TryGetProperty("bind", out var bindValue);
        var hasCidr = json.TryGetProperty("lan_cidr", out var cidrValue);
        if (!hasBind && !hasCidr) return new PanelSettings([], port, true);
        if (!hasBind || bindValue.ValueKind != JsonValueKind.String
                || !IPAddress.TryParse(bindValue.GetString(), out var bind) || bind.AddressFamily != AddressFamily.InterNetwork
                || bind.ToString() != bindValue.GetString())
            throw new InvalidDataException(FileName + " bind must be this PC's home network IPv4 address, such as 192.168.1.8 (or leave out bind and lan_cidr to find it by itself).");
        if (!hasCidr || cidrValue.ValueKind != JsonValueKind.String
                || cidrValue.GetString()!.Split('/') is not [var networkText, var prefixText]
                || !IPAddress.TryParse(networkText, out var network) || network.AddressFamily != AddressFamily.InterNetwork || network.ToString() != networkText
                || !int.TryParse(prefixText, System.Globalization.NumberStyles.None, System.Globalization.CultureInfo.InvariantCulture, out var prefix)
                || prefix is < 16 or > 30)
            throw new InvalidDataException(FileName + " lan_cidr must be the home subnet, /16 through /30, such as 192.168.1.0/24.");
        if (Masked(network, prefix) != ToUInt(network))
            throw new InvalidDataException(FileName + " lan_cidr must name the subnet's first address.");
        if (!Private(network, prefix))
            throw new InvalidDataException(FileName + " lan_cidr must be a private home subnet (10.x, 172.16-31.x or 192.168.x).");
        var home = new PanelHome(bind, network, prefix);
        var host = ToUInt(bind);
        var broadcast = ToUInt(network) | ~Mask(prefix);
        if (!home.Admits(bind) || host == ToUInt(network) || host == broadcast)
            throw new InvalidDataException(FileName + " bind must be a host address inside lan_cidr.");
        return new PanelSettings([home], port, false);
    }

    // An adapter's IPv4 address as Windows reports it.
    public sealed record PanelAdapter(IPAddress Address, int PrefixLength, bool HasGateway);

    // The home networks among the adapters: private, /16 through /30 (a wider office network is narrowed to the /16
    // around this PC), with a default gateway, in the order found. Duplicates and odd entries are dropped.
    public static IReadOnlyList<PanelHome> Discover(IEnumerable<PanelAdapter> adapters) {
        var homes = new List<PanelHome>();
        foreach (var adapter in adapters) {
            if (!adapter.HasGateway || adapter.Address.AddressFamily != AddressFamily.InterNetwork) continue;
            var prefix = Math.Clamp(adapter.PrefixLength, 16, 30);
            if (adapter.PrefixLength > 30) continue;
            var network = FromUInt(Masked(adapter.Address, prefix));
            if (!Private(network, prefix)) continue;
            var host = ToUInt(adapter.Address);
            if (host == ToUInt(network) || host == (ToUInt(network) | ~Mask(prefix))) continue;
            if (homes.Any(home => home.Bind.Equals(adapter.Address))) continue;
            homes.Add(new PanelHome(adapter.Address, network, prefix));
        }
        return homes;
    }

    // This PC's adapters that are up, skipping loopback and tunnels.
    public static IEnumerable<PanelAdapter> Adapters() {
        NetworkInterface[] interfaces;
        try { interfaces = NetworkInterface.GetAllNetworkInterfaces(); } catch (NetworkInformationException) { yield break; }
        foreach (var adapter in interfaces) {
            if (adapter.OperationalStatus != OperationalStatus.Up
                    || adapter.NetworkInterfaceType is NetworkInterfaceType.Loopback or NetworkInterfaceType.Tunnel) continue;
            IPInterfaceProperties properties;
            try { properties = adapter.GetIPProperties(); } catch (NetworkInformationException) { continue; }
            var gateway = properties.GatewayAddresses.Any(gateway => gateway.Address.AddressFamily == AddressFamily.InterNetwork
                && !gateway.Address.Equals(IPAddress.Any));
            foreach (var unicast in properties.UnicastAddresses)
                if (unicast.Address.AddressFamily == AddressFamily.InterNetwork)
                    yield return new PanelAdapter(unicast.Address, unicast.PrefixLength, gateway);
        }
    }

    // True for a peer inside any home subnet.
    public bool Admits(IPAddress? peer) => Homes.Any(home => home.Admits(peer));

    // The home whose address:port (or address:setup port) is this Host header and which admits the peer.
    public PanelHome? HomeFor(string? hostHeader, IPAddress? peer, bool setup) =>
        hostHeader == null ? null : Homes.FirstOrDefault(home => hostHeader == $"{home.Bind}:{(setup ? SetupPort : Port)}" && home.Admits(peer));

    private static bool Private(IPAddress network, int prefix) {
        var value = ToUInt(network);
        return (prefix >= 8 && (value & 0xFF000000) == 0x0A000000)
            || (prefix >= 12 && (value & 0xFFF00000) == 0xAC100000)
            || (prefix >= 16 && (value & 0xFFFF0000) == 0xC0A80000);
    }

    private static uint Mask(int prefix) => prefix == 0 ? 0 : uint.MaxValue << (32 - prefix);
    internal static uint Masked(IPAddress address, int prefix) => ToUInt(address) & Mask(prefix);
    internal static uint ToUInt(IPAddress address) {
        var bytes = address.GetAddressBytes();
        return (uint)bytes[0] << 24 | (uint)bytes[1] << 16 | (uint)bytes[2] << 8 | bytes[3];
    }
    private static IPAddress FromUInt(uint value) => new([(byte)(value >> 24), (byte)(value >> 16), (byte)(value >> 8), (byte)value]);
}
