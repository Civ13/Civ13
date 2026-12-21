using System.Text;
using System.Text.Json.Nodes;
using Civ13.Launcher.ViewRender;

namespace Civ13.Launcher.WebPanel;

// ---- Pictures of the view around a thing (phase 4) ----
// "view" asks the region's world for the view around a player, an object or a tile (the world's panel_view action,
// observe scope, radius 1 to 7, no HUD), reads the dump in parts as the panel agent naming the phone, and draws it with
// the launcher's view renderer (the same one the bot's Discord pictures use). The phone gets a PNG; it never sees the dump,
// a token or a path. The world holds one view per agent at a time, so the panel asks for one view at a time.
public delegate Task<RenderResult> ViewDraw(byte[] dump, CancellationToken cancel);

public sealed partial class PanelOperator {
    public const int ViewsPerMinute = 6;
    public const int ViewRadius = 7;
    // A dump is at most 4,000,000 characters (world PANEL_VIEW_MAX_BYTES) in parts of 24,000.
    public const int MaxViewParts = 170;
    // Parts asked for in a row before a one second rest, well under the world's 30 requests a second per agent.
    public const int ViewPartsPerSecond = 15;
    public static readonly TimeSpan ViewQueueWait = TimeSpan.FromSeconds(40);
    private ViewDraw? draw;
    private readonly Dictionary<string, Queue<DateTimeOffset>> views = [];
    private readonly SemaphoreSlim viewing = new(1, 1);

    public PanelOperator WithViews(ViewDraw? drawer) {
        draw = drawer;
        return this;
    }

    public async Task<PanelResponse> View(PanelDevice device, JsonObject body) {
        if (!device.Operator) return PanelResponse.Error(403, "This phone does not have the operator page. Turn it on in the launcher on the PC.");
        if (Text(body, "region", 32) is not { } regionId || Regions().FirstOrDefault(region => region.Id == regionId) is not { Port: > 0 } region)
            return PanelResponse.Error(404, "No such region.");
        if (body.Any(pair => pair.Key is not ("action" or "region" or "target" or "radius"))
                || Text(body, "target", 40) is not { } target || !TargetPattern().IsMatch(target))
            return PanelResponse.Error(400, "Send a player, an object or a tile to look around.");
        var radius = ViewRadius;
        if (body["radius"] is not null && (body["radius"] is not JsonValue given || !given.TryGetValue<int>(out radius) || radius is < 1 or > ViewRadius))
            return PanelResponse.Error(400, "The radius must be from 1 to " + ViewRadius + " tiles.");
        if (draw == null) return PanelResponse.Error(503, "This launcher cannot draw pictures.");
        if (Halted(regionId) is { } stopped) return PanelResponse.Error(409, stopped);
        if (!Allow(views, device.Id, ViewsPerMinute)) return PanelResponse.Error(429, "Too many pictures from this phone. Wait a minute.");
        if (!await viewing.WaitAsync(ViewQueueWait)) return PanelResponse.Error(503, "Busy drawing another picture. Try again in a moment.");
        try {
            var (error, first) = await Ask(device, region, "panel_view", new JsonObject { ["target"] = target, ["radius"] = radius });
            if (error != null) return error;
            if (Part(first, 1) is not { } opened) return PanelResponse.Error(502, "The world's view was not readable.");
            var (view, parts, text) = opened;
            var name = first is JsonObject head && head["name"] is JsonValue called && called.TryGetValue<string>(out var said) && said.Length > 0
                ? (said.Length > 60 ? said[..60] : said) : target;
            var dump = new StringBuilder(text);
            for (var part = 2; part <= parts; part++) {
                if ((part - 1) % ViewPartsPerSecond == 0) await pause(TimeSpan.FromSeconds(1));
                var (failed, next) = await Ask(device, region, "panel_view", new JsonObject { ["view"] = view, ["part"] = part });
                if (failed != null) return failed;
                if (Part(next, part) is not { } more || more.View != view || more.Parts != parts) return PanelResponse.Error(502, "The world's view was not readable.");
                dump.Append(more.Text);
            }
            var bytes = Encoding.UTF8.GetBytes(dump.ToString());
            if (bytes.Length > ViewRenderer.MaxDumpBytes) return PanelResponse.Error(413, "That view is too large to draw. Try a smaller radius.");
            using var cancel = new CancellationTokenSource(ViewRenderer.RenderLimit + TimeSpan.FromMinutes(2));
            var drawn = await draw(bytes, cancel.Token);
            if (drawn.Png is not { } png) {
                log?.WriteLine($"Panel operator: picture for {device.Name} in {region.Name} not drawn: {drawn.Error}");
                return PanelResponse.Error(drawn.Status is 400 or 413 ? 502 : 503, "The PC could not draw the picture: " + (drawn.Error ?? "it failed."));
            }
            return PanelResponse.Json(200, new JsonObject {
                ["region"] = regionId, ["target"] = target, ["name"] = name, ["radius"] = radius,
                ["png"] = Convert.ToBase64String(png),
            });
        } finally { viewing.Release(); }
    }

    // One part of the world's answer: the view number, how many parts and this part's text.
    private static (int View, int Parts, string Text)? Part(JsonNode? result, int part) {
        if (result is not JsonObject json || json["view"] is not JsonValue v || !v.TryGetValue<int>(out var view)
                || json["parts"] is not JsonValue p || !p.TryGetValue<int>(out var parts) || parts is < 1 or > MaxViewParts
                || json["part"] is not JsonValue n || !n.TryGetValue<int>(out var number) || number != part
                || json["text"] is not JsonValue t || !t.TryGetValue<string>(out var text))
            return null;
        return (view, parts, text);
    }
}
