using System.Net;
using System.Net.Sockets;
using System.Text.Json;

namespace Civ13.Launcher.WebPanel;

// The phone control panel's settings: <launcher root>\web-panel.json. Without that file there is no panel.
// Home Wi-Fi only (Val 2026-12-06): the panel listens on one private IPv4 address of this PC and admits only
// peers in that address's home subnet. No wildcard, public, IPv6 or forwarded address is accepted.
//   {"schema": 1, "bind": "192.168.1.8", "lan_cidr": "192.168.1.0/24", "port": 8443}
// The certificate download for pairing listens on port + 1 (plain HTTP, only while a pairing code is open).
public sealed record PanelSettings(IPAddress Bind, IPAddress Network, int PrefixLength, int Port) {
    public const string FileName = "web-panel.json";
    public const string StateFolder = "web-panel";

    public int SetupPort => Port + 1;
    public string Origin => $"https://{Bind}:{Port}";
    public string Authority => $"{Bind}:{Port}";
    public string SetupAuthority => $"{Bind}:{SetupPort}";
    public string CertificateAddress => $"http://{SetupAuthority}/ca.cer";

    public static string StateDir(string root) => Path.Combine(root, StateFolder);

    public static PanelSettings? Load(string root) {
        var path = Path.Combine(root, FileName);
        return File.Exists(path) ? Parse(File.ReadAllText(path)) : null;
    }

    public static PanelSettings Parse(string text) {
        using var document = JsonDocument.Parse(text);
        var json = document.RootElement;
        if (json.ValueKind != JsonValueKind.Object) throw new InvalidDataException(FileName + " must be a JSON object.");
        foreach (var property in json.EnumerateObject())
            if (property.Name is not ("schema" or "bind" or "lan_cidr" or "port"))
                throw new InvalidDataException(FileName + " has an unknown setting: " + property.Name + ".");
        if (!json.TryGetProperty("schema", out var schema) || schema.ValueKind != JsonValueKind.Number || !schema.TryGetInt32(out var version) || version != 1)
            throw new InvalidDataException(FileName + " requires schema 1.");
        if (!json.TryGetProperty("bind", out var bindValue) || bindValue.ValueKind != JsonValueKind.String
                || !IPAddress.TryParse(bindValue.GetString(), out var bind) || bind.AddressFamily != AddressFamily.InterNetwork
                || bind.ToString() != bindValue.GetString())
            throw new InvalidDataException(FileName + " bind must be this PC's home network IPv4 address, such as 192.168.1.8.");
        if (!json.TryGetProperty("lan_cidr", out var cidrValue) || cidrValue.ValueKind != JsonValueKind.String
                || cidrValue.GetString()!.Split('/') is not [var networkText, var prefixText]
                || !IPAddress.TryParse(networkText, out var network) || network.AddressFamily != AddressFamily.InterNetwork || network.ToString() != networkText
                || !int.TryParse(prefixText, System.Globalization.NumberStyles.None, System.Globalization.CultureInfo.InvariantCulture, out var prefix)
                || prefix is < 16 or > 30)
            throw new InvalidDataException(FileName + " lan_cidr must be the home subnet, /16 through /30, such as 192.168.1.0/24.");
        if (Masked(network, prefix) != ToUInt(network))
            throw new InvalidDataException(FileName + " lan_cidr must name the subnet's first address.");
        if (!Private(network, prefix))
            throw new InvalidDataException(FileName + " lan_cidr must be a private home subnet (10.x, 172.16-31.x or 192.168.x).");
        var settings = new PanelSettings(bind, network, prefix, 0);
        var host = ToUInt(bind);
        var broadcast = ToUInt(network) | ~Mask(prefix);
        if (!settings.Admits(bind) || host == ToUInt(network) || host == broadcast)
            throw new InvalidDataException(FileName + " bind must be a host address inside lan_cidr.");
        if (!json.TryGetProperty("port", out var portValue) || portValue.ValueKind != JsonValueKind.Number || !portValue.TryGetInt32(out var port)
                || port is < 1024 or > 65534)
            throw new InvalidDataException(FileName + " port must be 1024 through 65534 (the next port serves the pairing certificate).");
        return settings with { Port = port };
    }

    // True for an IPv4 peer (or an IPv4-mapped IPv6 one) inside the home subnet.
    public bool Admits(IPAddress? peer) {
        if (peer == null) return false;
        if (peer.IsIPv4MappedToIPv6) peer = peer.MapToIPv4();
        return peer.AddressFamily == AddressFamily.InterNetwork && Masked(peer, PrefixLength) == ToUInt(Network);
    }

    private static bool Private(IPAddress network, int prefix) {
        var value = ToUInt(network);
        return (prefix >= 8 && (value & 0xFF000000) == 0x0A000000)
            || (prefix >= 12 && (value & 0xFFF00000) == 0xAC100000)
            || (prefix >= 16 && (value & 0xFFFF0000) == 0xC0A80000);
    }

    private static uint Mask(int prefix) => prefix == 0 ? 0 : uint.MaxValue << (32 - prefix);
    private static uint Masked(IPAddress address, int prefix) => ToUInt(address) & Mask(prefix);
    private static uint ToUInt(IPAddress address) {
        var bytes = address.GetAddressBytes();
        return (uint)bytes[0] << 24 | (uint)bytes[1] << 16 | (uint)bytes[2] << 8 | bytes[3];
    }
}
