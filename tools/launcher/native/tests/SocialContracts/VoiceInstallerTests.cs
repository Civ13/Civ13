using System.IO.Compression;
using System.Security.Cryptography;
using Civ13.Launcher;
using Civ13.Launcher.Social;

// "Voice chat": installing the voice app from the launcher's release
// (civ13-voice.zip), the install stamp, updating only launcher-made installs,
// and removal. Fake transport and record in a temporary folder; no network.
internal static class VoiceInstallerTests {
    private static int assertions;
    private static void Check(bool value, string message) { assertions++; if (!value) throw new Exception(message); }
    private static async Task Refused(Func<Task> action, string message) {
        assertions++;
        try { await action(); } catch (Exception e) when (e is InvalidDataException or ArgumentException) { return; }
        throw new Exception(message);
    }
    private sealed class Transport(byte[] zip) : ITransport {
        internal readonly List<string> Urls = [];
        public Task<string> Text(string url) => throw new InvalidOperationException("No text fetch expected.");
        public Task Download(string url, string destination) { Urls.Add(url); File.WriteAllBytes(destination, zip); return Task.CompletedTask; }
    }
    private sealed class Record(string? sha) : IReleaseRecord {
        internal readonly List<(string, string)> Asked = [];
        public Task<string?> AssetSha256(string tag, string asset) { Asked.Add((tag, asset)); return Task.FromResult(sha); }
    }
    private static byte[] Zip(params (string Name, string Text)[] files) {
        using var memory = new MemoryStream();
        using (var archive = new ZipArchive(memory, ZipArchiveMode.Create, true))
            foreach (var (name, text) in files) {
                using var writer = new StreamWriter(archive.CreateEntry(name).Open());
                writer.Write(text);
            }
        return memory.ToArray();
    }
    private static string Sha(byte[] bytes) => Convert.ToHexString(SHA256.HashData(bytes)).ToLowerInvariant();
    private static byte[] Good(string marker = "v1") => Zip(("civ13-voice.exe", "MZ" + marker), ("discord_partner_sdk.dll", "dll"),
        ("License-Notices.txt", "notices"), ("civ13-voice.json", "{\"schema\":1,\"team_chat\":1}"));

    private static async Task Install() {
        var dir = Path.Combine(Path.GetTempPath(), "civ13-voice-install-" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(dir);
        try {
            var voice = VoiceInstaller.Folder(dir);
            var exe = Path.Combine(voice, VoiceChat.Executable);
            Check(VoiceInstaller.Url("2.16.0") == "https://github.com/valzargaming/byond-server-manager/releases/download/launcher-v2.16.0/civ13-voice.zip", "The asset URL changed.");
            Check(VoiceInstaller.InstalledTag(dir) == null && !VoiceInstaller.NeedsUpdate(dir, "2.16.0"), "Nothing installed, nothing to update.");

            var zip = Good();
            await Refused(() => VoiceInstaller.Install(dir, "2.16.0", new Transport(zip), new Record(new string('0', 64))), "A digest mismatch was installed.");
            Check(!Directory.Exists(voice), "A refused download left a voice folder.");
            var none = new Transport(zip);
            await Refused(() => VoiceInstaller.Install(dir, "2.16.0", none, new Record(null)), "A release without the voice app was installed.");
            Check(none.Urls.Count == 0, "Downloaded without a release record.");

            var record = new Record(Sha(zip)); var transport = new Transport(zip);
            var line = await VoiceInstaller.Install(dir, "2.16.0", transport, record);
            Check(record.Asked.Single() == ("launcher-v2.16.0", "civ13-voice.zip") && transport.Urls.Single() == VoiceInstaller.Url("2.16.0"), "Asked the wrong release.");
            Check(Directory.GetFiles(voice).Select(Path.GetFileName).Order().SequenceEqual(
                ["civ13-voice-installed.json", "civ13-voice.exe", "civ13-voice.json", "discord_partner_sdk.dll", "License-Notices.txt"]), "The install holds other files.");
            Check(VoiceChat.Installed(dir) == exe && VoiceChat.DeclaresTeamChat(exe) && line.Contains("launcher-v2.16.0"), "The voice app was not found after installing.");
            Check(VoiceInstaller.InstalledTag(dir) == "launcher-v2.16.0", "The install stamp names its release.");
            Check(!VoiceInstaller.NeedsUpdate(dir, "2.16.0") && VoiceInstaller.NeedsUpdate(dir, "2.17.0"), "Only another launcher release updates it.");
            Check(!Directory.EnumerateDirectories(dir, "voice-*").Any(), "Install left staging folders.");

            foreach (var bad in new[] {
                Zip(("civ13-voice.exe", "MZ"), ("discord_partner_sdk.dll", "dll"), ("run.bat", "x")),
                Zip(("civ13-voice.exe", "MZ"), ("../discord_partner_sdk.dll", "dll")),
                Zip(("voice/civ13-voice.exe", "MZ"), ("discord_partner_sdk.dll", "dll")),
                Zip(("discord_partner_sdk.dll", "dll")),
                Zip(("civ13-voice.exe", "MZ"), ("discord_partner_sdk.dll", "dll"), (VoiceInstaller.Stamp, "{\"schema\":1,\"tag\":\"launcher-v9.9.9\"}")),
                Zip(("civ13-voice.exe", "MZ"), ("discord_partner_sdk.dll", "a"), ("DISCORD_PARTNER_SDK.dll", "b")) }) {
                await Refused(() => VoiceInstaller.Install(dir, "2.17.0", new Transport(bad), new Record(Sha(bad))), "A zip with unexpected files was installed.");
                Check(File.ReadAllText(exe) == "MZv1" && VoiceInstaller.InstalledTag(dir) == "launcher-v2.16.0", "A refused update damaged the install.");
            }

            // A standalone Rigmesh voice zip (no Discord SDK DLL) is accepted.
            var standalone = Zip(("civ13-voice.exe", "MZstandalone"), ("civ13-voice.json", "{\"schema\":1,\"team_chat\":2}"));
            await VoiceInstaller.Install(dir, "2.17.0", new Transport(standalone), new Record(Sha(standalone)));
            Check(File.ReadAllText(exe) == "MZstandalone" && !File.Exists(Path.Combine(voice, "discord_partner_sdk.dll")) && VoiceInstaller.InstalledTag(dir) == "launcher-v2.17.0",
                "A standalone Rigmesh voice zip was not installed.");

            // The next launcher's release replaces it whole.
            var next = Zip(("civ13-voice.exe", "MZv2"), ("discord_partner_sdk.dll", "dll"));
            await VoiceInstaller.Install(dir, "2.17.0", new Transport(next), new Record(Sha(next)));
            Check(File.ReadAllText(exe) == "MZv2" && !File.Exists(Path.Combine(voice, VoiceChat.Manifest)) && VoiceInstaller.InstalledTag(dir) == "launcher-v2.17.0",
                "An update did not replace the install.");

            // A voice app unpacked by hand (no stamp, extra files) is never updated.
            Directory.Delete(voice, true);
            Directory.CreateDirectory(voice);
            File.WriteAllText(exe, "MZhand");
            File.WriteAllText(Path.Combine(voice, "discord_krisp.dll"), "krisp");
            Check(VoiceChat.Installed(dir) == exe && VoiceInstaller.InstalledTag(dir) == null && !VoiceInstaller.NeedsUpdate(dir, "2.17.0"),
                "A hand-made install would be updated.");
            foreach (var stamp in new[] { "{\"schema\":2,\"tag\":\"launcher-v2.0.0\"}", "{\"schema\":1,\"tag\":\"v2\"}", "{\"schema\":1}", "[]", "nope" }) {
                File.WriteAllText(Path.Combine(voice, VoiceInstaller.Stamp), stamp);
                Check(VoiceInstaller.InstalledTag(dir) == null, "A malformed stamp was trusted: " + stamp);
            }
            File.WriteAllText(Path.Combine(voice, VoiceInstaller.Stamp), "{\"schema\":1,\"tag\":\"launcher-v2.15.0\"}");
            File.Delete(exe);
            Check(!VoiceInstaller.NeedsUpdate(dir, "2.16.0"), "A stamp without the voice app is not an install to update.");

            Directory.CreateDirectory(Path.Combine(dir, "voice-stage-old"));
            Directory.CreateDirectory(Path.Combine(dir, "voice-old-old"));
            Check(VoiceInstaller.Remove(dir) && !Directory.Exists(voice), "Remove did not take the voice app away.");
            Check(!Directory.EnumerateDirectories(dir, "voice*").Any(), "Remove left folders behind.");
            Check(!VoiceInstaller.Remove(dir), "Removing nothing reported a removal.");
        } finally { Directory.Delete(dir, true); }
    }

    internal static int Run() {
        assertions = 0; Install().GetAwaiter().GetResult();
        return assertions;
    }
}
