using System.Net;
using System.Text;
using Civ13.Launcher;
using Civ13.Launcher.Social;

// The footer "Discord" entry: the minimum-age answer, one sign-in for the
// account and friends, declines and failures with Retry, and Unlink revoking
// and clearing. Fake HTTP, fake companion requests, a temporary folder; no
// browser, process or network.
internal static class DiscordLinkTests {
    private static int assertions;
    private static void Check(bool value, string message) { assertions++; if (!value) throw new Exception(message); }

    private sealed class FakeHttp(Func<HttpRequestMessage, (HttpStatusCode, string)> answer) : HttpMessageHandler {
        internal readonly List<string> Urls = [];
        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken) {
            Urls.Add(request.RequestUri!.AbsoluteUri);
            var (status, text) = answer(request);
            return Task.FromResult(new HttpResponseMessage(status) { Content = new StringContent(text, Encoding.UTF8, "application/json") });
        }
    }

    private static string Folder() {
        var dir = Path.Combine(Path.GetTempPath(), "civ13-discord-link-" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(dir);
        return dir;
    }

    private static void Age() {
        var dir = Folder();
        try {
            Check(DiscordAge.Load(dir) == DiscordAgeAnswer.Unknown && !DiscordAge.Confirmed(dir), "A new launcher assumed an age answer.");
            DiscordAge.Save(dir, DiscordAgeAnswer.Confirmed);
            Check(DiscordAge.Load(dir) == DiscordAgeAnswer.Confirmed && DiscordAge.Confirmed(dir), "A yes was not kept.");
            DiscordAge.Save(dir, DiscordAgeAnswer.Declined);
            Check(DiscordAge.Load(dir) == DiscordAgeAnswer.Declined && !DiscordAge.Confirmed(dir), "A no was not kept.");
            DiscordAge.Save(dir, DiscordAgeAnswer.Unknown);
            Check(!File.Exists(Path.Combine(dir, DiscordAge.FileName)), "Forgetting the answer kept the file.");
            foreach (var bad in new[] { "{not json", "{\"schema\":2,\"meets_minimum_age\":true}", "{\"schema\":1,\"meets_minimum_age\":1}", "[]" }) {
                File.WriteAllText(Path.Combine(dir, DiscordAge.FileName), bad);
                Check(DiscordAge.Load(dir) == DiscordAgeAnswer.Unknown, "A malformed answer counted: " + bad);
            }
        } finally { Directory.Delete(dir, true); }
    }

    private static async Task Flow() {
        var dir = Folder();
        try {
            var modes = new List<SocialMode>();
            var running = true;
            var session = new FriendsSession([], m => { modes.Add(m); return running; }, (_, _) => 1);
            var link = new DiscordLink(dir, null, () => session);
            var changes = 0;
            link.Changed += () => changes++;
            Check(link.Step == DiscordLinkStep.AskAge, "Linking was offered before the age question.");
            await link.Link();
            Check(modes.Count == 0, "Sign-in ran before the age question.");

            // A no keeps everything off and unlinks.
            session.Apply(new SocialStatusUpdate(SocialState.Ready, 9, "Val"));
            session.Apply(new DirectMessageUpdate(new DirectMessage(5, 5, DateTimeOffset.UnixEpoch, false, false, "hello")));
            await link.AnswerAge(false);
            Check(link.Step == DiscordLinkStep.AgeDeclined && link.Notice == DiscordAge.DeclinedText, "A no did not turn Discord off.");
            Check(modes.SequenceEqual([SocialMode.SignOut]) && session.State == SocialState.SignedOut && !session.Contacts.Any(), "A no did not unlink and clear messages.");
            await link.Link();
            Check(modes.Count == 1, "Sign-in ran after a no.");
            Check(new DiscordLink(dir, null, () => session).Step == DiscordLinkStep.AgeDeclined, "The no was not stored.");
            link.ForgetAge();
            Check(link.Step == DiscordLinkStep.AskAge, "Change my answer did not ask again.");

            // A yes, then sign-in through the companion, declined in Discord, then Retry.
            await link.AnswerAge(true);
            Check(link.Step == DiscordLinkStep.NotLinked && link.CanLink, "Linking was not offered after a yes.");
            await link.Link();
            Check(modes[^1] == SocialMode.MayAsk && link.Notice.Contains("Discord window"), "The companion was not asked to sign in.");
            session.Apply(new SocialStatusUpdate(SocialState.SigningIn, 0, ""));
            Check(link.Step == DiscordLinkStep.Linking, "Linking state not shown.");
            session.Apply(new SocialStatusUpdate(SocialState.SignedOut, 0, ""));
            Check(link.Step == DiscordLinkStep.NotLinked && link.CanRetry && link.Notice.Contains("chose not to link"), "A decline was not explained with Retry.");
            await link.Link();
            session.Apply(new SocialStatusUpdate(SocialState.Failed, 0, ""));
            Check(link.CanRetry && link.Notice.Contains("did not connect"), "A failure was not explained with Retry.");
            await link.Link();
            session.Apply(new SocialStatusUpdate(SocialState.Ready, 9, "Val"));
            Check(link.Step == DiscordLinkStep.Linked && link.SocialName == "Val" && !link.CanRetry, "A finished sign-in was not shown as linked.");

            // Companion not running: a plain message, no hang.
            running = false;
            session.Apply(new SocialStatusUpdate(SocialState.SignedOut, 0, ""));
            await link.Link();
            Check(link.Notice.Contains("not running") && link.CanRetry, "A stopped companion was not explained.");
            running = true;

            // Unlink with the companion stopped removes its saved sign-in and says Discord was not told.
            Directory.CreateDirectory(Path.Combine(dir, DiscordLink.CompanionTokenFolder));
            var saved = Path.Combine(dir, DiscordLink.CompanionTokenFolder, DiscordLink.CompanionTokenFile);
            File.WriteAllText(saved, "x");
            running = false;
            Check(!await link.Unlink() && !File.Exists(saved) && link.Notice.Contains("Authorized Apps"), "Unlink without the companion kept or hid its sign-in.");
            running = true;
            File.WriteAllText(saved, "x");
            Check(await link.Unlink() && File.Exists(saved), "Unlink raced the companion's own revoke.");
            Check(changes > 5, "The window was not told about changes.");
        } finally { Directory.Delete(dir, true); }
    }

    private static async Task Account() {
        var dir = Folder();
        try {
            DiscordAge.Save(dir, DiscordAgeAnswer.Confirmed);
            var settings = new DiscordSignInSettings("223456789012345678", new Uri("https://signin.example.test/signin"));
            var http = new FakeHttp(_ => (HttpStatusCode.OK, "{}"));
            using var client = new HttpClient(http);
            var signIn = new DiscordSignIn(settings, dir, client, _ => false, "https://discord.test/api");
            Exception? next = new DiscordSignInDeclinedException("You chose not to link on Discord's page. Nothing was linked.");
            var link = new DiscordLink(dir, signIn, () => null, _ => next == null ? Task.CompletedTask : Task.FromException(next));
            Check(link.CanLink && link.Step == DiscordLinkStep.NotLinked, "Account sign-in alone was not offered.");
            await link.Link();
            Check(link.CanRetry && link.Notice.Contains("chose not to link") && link.Step == DiscordLinkStep.NotLinked, "A decline on Discord's page was not explained with Retry.");
            next = new DiscordSignInException("Could not open the browser for Discord sign-in.");
            await link.Link();
            Check(link.CanRetry && link.Notice.StartsWith("Sign-in did not finish") && link.Step == DiscordLinkStep.NotLinked, "A failed sign-in was not explained with Retry.");
            next = null;
            File.WriteAllText(Path.Combine(dir, DiscordSignIn.FileName), "{\"refresh_token\": \"r-1\"}");
            Check(link.Step == DiscordLinkStep.Linked && link.AccountLinked, "A saved account sign-in was not shown as linked.");
            Check(await link.Unlink() && !link.AccountLinked && http.Urls.Single() == "https://discord.test/api/oauth2/token/revoke", "Unlink did not revoke the account sign-in.");
            Check(link.Step == DiscordLinkStep.NotLinked, "Unlink left the entry linked.");
            Check(!new DiscordLink(dir, null, () => null).CanLink, "Linking offered with nothing to link.");
        } finally { Directory.Delete(dir, true); }
    }

    public static int Run() {
        assertions = 0;
        Age();
        Flow().GetAwaiter().GetResult();
        Account().GetAwaiter().GetResult();
        return assertions;
    }
}
