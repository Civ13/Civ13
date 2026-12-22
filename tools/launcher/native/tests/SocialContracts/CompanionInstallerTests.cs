using System.IO.Compression;
using System.Security.Cryptography;
using System.Text;
using Civ13.Launcher;
using Civ13.Launcher.Social;

// "Show Join button on Discord": the release record's digest, the download
// check, what a zip may hold, the swap into social\ and removal. Fake transport
// and record in a temporary folder; no network.
internal static class CompanionInstallerTests {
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
    private static byte[] Good(string marker = "v1") => Zip(("civ13-social-companion.exe", "MZ" + marker), ("discord_partner_sdk.dll", "dll"),
        ("License-Notices.txt", "notices"), ("civ13-social.json", "{\"schema\":1,\"social\":1}"));

    private static void Digest() {
        const string tag = "launcher-v2.9.0";
        var hex = new string('a', 64);
        string Release(string name, string digest, string releaseTag = tag, bool draft = false) =>
            $"{{\"tag_name\":\"{releaseTag}\",\"draft\":{(draft ? "true" : "false")},\"assets\":[{{\"name\":\"Civ13.exe\",\"digest\":\"sha256:{new string('b', 64)}\"}},{{\"name\":\"{name}\",\"digest\":\"{digest}\"}}]}}";
        Check(CompanionInstaller.DigestFrom(Release("civ13-social.zip", "sha256:" + hex.ToUpperInvariant()), tag, "civ13-social.zip") == hex, "The asset digest was not read.");
        Check(CompanionInstaller.DigestFrom(Release("other.zip", "sha256:" + hex), tag, "civ13-social.zip") == null, "A missing asset gave a digest.");
        Check(CompanionInstaller.DigestFrom(Release("civ13-social.zip", "sha256:" + hex, "launcher-v2.8.0"), tag, "civ13-social.zip") == null, "Another release's record was used.");
        Check(CompanionInstaller.DigestFrom(Release("civ13-social.zip", "sha256:" + hex, draft: true), tag, "civ13-social.zip") == null, "A draft release was trusted.");
        Check(CompanionInstaller.DigestFrom(Release("civ13-social.zip", "md5:" + hex), tag, "civ13-social.zip") == null, "A non-SHA-256 digest was used.");
        Check(CompanionInstaller.DigestFrom(Release("civ13-social.zip", "sha256:" + hex[..63] + "z"), tag, "civ13-social.zip") == null, "A malformed digest was used.");
        Check(CompanionInstaller.Url("2.9.0") == "https://github.com/valzargaming/byond-server-manager/releases/download/launcher-v2.9.0/civ13-social.zip", "The asset URL changed.");
        assertions++;
        try { CompanionInstaller.Tag("2.9.0-beta"); throw new Exception("A non-release version made a tag."); } catch (ArgumentException) { }
    }

    private static async Task Install() {
        var dir = Path.Combine(Path.GetTempPath(), "civ13-companion-install-" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(dir);
        try {
            var social = CompanionInstaller.Folder(dir);
            // A mismatch is refused and nothing is installed.
            var zip = Good();
            await Refused(() => CompanionInstaller.Install(dir, "2.9.0", new Transport(zip), new Record(new string('0', 64))), "A digest mismatch was installed.");
            Check(!Directory.Exists(social), "A refused download left a social folder.");
            // No companion on the release: refused before any download.
            var none = new Transport(zip);
            await Refused(() => CompanionInstaller.Install(dir, "2.9.0", none, new Record(null)), "A release without the asset was installed.");
            Check(none.Urls.Count == 0, "Downloaded without a release record.");
            // A good one installs exactly the four files.
            var record = new Record(Sha(zip)); var transport = new Transport(zip);
            var line = await CompanionInstaller.Install(dir, "2.9.0", transport, record);
            Check(record.Asked.Single() == ("launcher-v2.9.0", "civ13-social.zip") && transport.Urls.Single() == CompanionInstaller.Url("2.9.0"), "Asked the wrong release.");
            Check(Directory.GetFiles(social).Select(Path.GetFileName).Order().SequenceEqual(["civ13-social-companion.exe", "civ13-social.json", "discord_partner_sdk.dll", "License-Notices.txt"]),
                "The install holds other files.");
            Check(SdkPresence.Installed(dir) != null && line.Contains("launcher-v2.9.0"), "The companion was not found after installing.");
            Check(!Directory.EnumerateDirectories(dir, "social-*").Any(), "Install left staging folders.");
            // A bad zip keeps the installed one.
            foreach (var bad in new[] {
                Zip(("civ13-social-companion.exe", "MZ"), ("discord_partner_sdk.dll", "dll"), ("run.bat", "x")),
                Zip(("civ13-social-companion.exe", "MZ"), ("../discord_partner_sdk.dll", "dll")),
                Zip(("social/civ13-social-companion.exe", "MZ"), ("discord_partner_sdk.dll", "dll")),
                Zip(("civ13-social-companion.exe", "MZ")),
                Zip(("civ13-social-companion.exe", "MZ"), ("discord_partner_sdk.dll", "a"), ("DISCORD_PARTNER_SDK.dll", "b")) }) {
                await Refused(() => CompanionInstaller.Install(dir, "2.9.0", new Transport(bad), new Record(Sha(bad))), "A zip with unexpected files was installed.");
                Check(File.ReadAllText(Path.Combine(social, "civ13-social-companion.exe")) == "MZv1", "A refused update damaged the install.");
            }
            await Refused(() => CompanionInstaller.Install(dir, "2.9.0", new Transport([1, 2, 3]), new Record(Sha([1, 2, 3]))), "A non-zip was installed.");
            // An update replaces it whole.
            var next = Zip(("civ13-social-companion.exe", "MZv2"), ("discord_partner_sdk.dll", "dll"));
            await CompanionInstaller.Install(dir, "2.9.0", new Transport(next), new Record(Sha(next)));
            Check(File.ReadAllText(Path.Combine(social, "civ13-social-companion.exe")) == "MZv2" && !File.Exists(Path.Combine(social, "civ13-social.json")), "An update did not replace the install.");
            // Leftovers of an interrupted install go away on the next one.
            Directory.CreateDirectory(Path.Combine(dir, "social-stage-old"));
            Directory.CreateDirectory(Path.Combine(dir, "social-old-old"));
            // Removal takes social\ away and keeps everything else.
            File.WriteAllText(Path.Combine(dir, PresenceSettings.FileName), "{}");
            Check(CompanionInstaller.Remove(dir) && !Directory.Exists(social) && File.Exists(Path.Combine(dir, PresenceSettings.FileName)), "Remove did not take the companion away cleanly.");
            Check(!Directory.EnumerateDirectories(dir, "social*").Any(), "Remove left folders behind.");
            Check(!CompanionInstaller.Remove(dir), "Removing nothing reported a removal.");
            // The setting round trip keeps the rest of discord.json.
            File.WriteAllText(Path.Combine(dir, PresenceSettings.FileName), "{\"application_id\":\"123456789012345678\",\"show_activity\":false}");
            PresenceSettings.SaveSdkPresence(dir, true);
            var settings = PresenceSettings.Load(dir);
            Check(settings.SdkPresence && !settings.ShowActivity && settings.ApplicationId == "123456789012345678", "Saving sdk_presence changed other settings.");
            PresenceSettings.SaveSdkPresence(dir, false);
            Check(!PresenceSettings.Load(dir).SdkPresence, "sdk_presence did not turn off.");
        } finally { Directory.Delete(dir, true); }
    }

    internal static int Run() {
        assertions = 0; Digest(); Install().GetAwaiter().GetResult();
        return assertions;
    }
}
