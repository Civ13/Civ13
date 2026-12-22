using Civ13.Launcher.Social;

namespace Civ13.Launcher;

// The footer "Discord" entry (docs/discord-age.md). One place for everything
// Discord: the minimum-age question, then one "Sign in with Discord" that links
// both the Civ13 account sign-in (DiscordSignIn: join tickets, browser) and,
// when the Social SDK companion runs, friends and messages (FriendsSession:
// Discord's own prompt). Unlink undoes both: Discord revokes each grant, the
// launcher forgets them, and friends and messages are cleared at once.
// No window and no process here; the dialog and the tests drive it.
public enum DiscordLinkStep { AskAge, AgeDeclined, NotLinked, Linking, Linked }

public sealed class DiscordLink {
    public const string Explain =
        "Linking your Discord account lets you:\n" +
        "- see which friends are online and which server they play on\n" +
        "- show what you play on your Discord profile, with a Join button for friends\n" +
        "- send and read direct messages that sync with Discord\n" +
        "- prove your Discord account to Civ13 servers when you join\n" +
        "Discord opens to ask you. You can unlink at any time here.";
    // Where the companion keeps its Social SDK sign-in (token_store_windows.cpp).
    public const string CompanionTokenFolder = "discord-social";
    public const string CompanionTokenFile = "discord-signin.bin";

    private readonly string root;
    private readonly DiscordSignIn? account;
    private readonly Func<FriendsSession?> social;
    private readonly Func<CancellationToken, Task> accountSignIn;
    private FriendsSession? watched;
    private bool socialAsked;

    public DiscordAgeAnswer Age { get; private set; }
    public bool Busy { get; private set; }
    // The last outcome to show under the buttons, and whether Retry fits it.
    public string Notice { get; private set; } = "";
    public bool CanRetry { get; private set; }
    public event Action? Changed;

    // accountSignIn replaces the browser sign-in in tests.
    public DiscordLink(string root, DiscordSignIn? account, Func<FriendsSession?> social, Func<CancellationToken, Task>? accountSignIn = null) {
        this.root = root; this.account = account; this.social = social;
        this.accountSignIn = accountSignIn ?? (token => account?.SignInInteractive(token) ?? Task.CompletedTask);
        Age = DiscordAge.Load(root);
    }

    public bool AccountLinked => account?.SignedIn == true;
    public bool SocialLinked => social()?.State == SocialState.Ready;
    public bool CanLink => account != null || social() is { State: not SocialState.Unsupported };
    public string? SocialName => social() is { State: SocialState.Ready } s ? s.SelfName : null;

    public DiscordLinkStep Step => Age switch {
        DiscordAgeAnswer.Unknown => DiscordLinkStep.AskAge,
        DiscordAgeAnswer.Declined => DiscordLinkStep.AgeDeclined,
        _ when Busy || (socialAsked && social()?.State is SocialState.SigningIn or SocialState.Connecting) => DiscordLinkStep.Linking,
        _ when AccountLinked || SocialLinked => DiscordLinkStep.Linked,
        _ => DiscordLinkStep.NotLinked,
    };

    // A "no" turns every Discord feature off and unlinks what was linked.
    public async Task AnswerAge(bool meetsMinimum) {
        Age = meetsMinimum ? DiscordAgeAnswer.Confirmed : DiscordAgeAnswer.Declined;
        DiscordAge.Save(root, Age);
        Notice = meetsMinimum ? "" : DiscordAge.DeclinedText;
        CanRetry = false;
        if (!meetsMinimum) await Unlink(quiet: true);
        Changed?.Invoke();
    }

    public void ForgetAge() {
        Age = DiscordAgeAnswer.Unknown;
        DiscordAge.Save(root, Age);
        Notice = ""; CanRetry = false;
        Changed?.Invoke();
    }

    public async Task Link(CancellationToken cancellationToken = default) {
        if (Age != DiscordAgeAnswer.Confirmed || Busy) return;
        Busy = true; Notice = ""; CanRetry = false;
        Changed?.Invoke();
        try {
            if (account is { SignedIn: false }) {
                try { await accountSignIn(cancellationToken); }
                catch (DiscordSignInDeclinedException e) { Notice = e.Message; CanRetry = true; return; }
                catch (DiscordSignInException e) { Notice = "Sign-in did not finish: " + e.Message; CanRetry = true; return; }
            }
            if (social() is { } s && s.State is SocialState.SignedOut or SocialState.Off or SocialState.Failed) {
                Watch(s);
                socialAsked = true;
                if (!s.SignIn()) {
                    socialAsked = false;
                    Notice = AccountLinked ? "Linked. Friends and messages need the Discord companion running: turn on \"Show Join button on Discord\"." : "The Discord companion is not running right now.";
                    CanRetry = !AccountLinked;
                    return;
                }
                Notice = "Allow Civ13 in the Discord window that opened.";
                return;
            }
            Notice = AccountLinked || SocialLinked ? "Linked to Discord." : "";
        } finally {
            Busy = false;
            Changed?.Invoke();
        }
    }

    // Follows the companion's answer to the sign-in it was asked for.
    private void Watch(FriendsSession s) {
        if (ReferenceEquals(watched, s)) return;
        if (watched != null) watched.Changed -= SocialChanged;
        watched = s;
        s.Changed += SocialChanged;
    }

    private void SocialChanged() {
        if (watched == null || !socialAsked) return;
        switch (watched.State) {
            case SocialState.Ready:
                socialAsked = false; Notice = "Linked to Discord as " + watched.SelfName + "."; CanRetry = false; break;
            case SocialState.SignedOut or SocialState.Off:
                socialAsked = false; Notice = "You chose not to link friends and messages in Discord. Nothing was linked."; CanRetry = true; break;
            case SocialState.Failed:
                socialAsked = false; Notice = "Discord did not connect. Check that Discord is running, then Retry."; CanRetry = true; break;
            case SocialState.Unsupported:
                socialAsked = false; Notice = "The Discord companion stopped. Friends and messages are unavailable."; CanRetry = false; break;
            default: return;
        }
        Changed?.Invoke();
    }

    // Revokes both grants at Discord where it can, forgets them here, and
    // clears friends and messages now rather than when the companion answers.
    public async Task<bool> Unlink(bool quiet = false) {
        var confirmed = true;
        if (account != null) confirmed &= await account.Unlink();
        // A running companion revokes and forgets its own sign-in; otherwise its saved file goes unrevoked.
        var companionSignedOut = false;
        if (social() is { } s) {
            socialAsked = false;
            companionSignedOut = s.SignOut();
            s.Apply(new SocialStatusUpdate(SocialState.SignedOut, 0, ""));
        }
        var saved = Path.Combine(root, CompanionTokenFolder, CompanionTokenFile);
        if (!companionSignedOut && File.Exists(saved)) {
            confirmed = false;
            try { File.Delete(saved); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
        }
        if (!quiet) {
            Notice = confirmed ? "Unlinked. Discord no longer lets Civ13 use your account, and friends and messages were cleared."
                : "Unlinked here; friends and messages were cleared. Discord could not be reached to confirm, so you can also remove Civ13 under Discord Settings > Authorized Apps.";
            CanRetry = false;
            Changed?.Invoke();
        }
        return confirmed;
    }
}
