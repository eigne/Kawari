using System.Numerics;
using Dalamud.Bindings.ImGui;
using Dalamud.Interface.Textures;
using Dalamud.Interface.Textures.TextureWraps;
using Dalamud.Interface.Windowing;
using Dalamud.Plugin.Services;
using Lumina.Excel.Sheets;

namespace Kawari.FeastHud;

internal sealed class ScoreboardWindow(IDataManager data, ITextureProvider textures) : Window("Match results###KawariFeastResults")
{
    private const string ResultAtlas = "ui/uld/colosseumresult_hr1.tex";
    // Part list 10 in pvpcolosseumresult.uld. UVs use the base atlas size
    // because the high-resolution atlas doubles both positions and dimensions.
    private static readonly Vector2 AtlasSize = new(304, 476);
    private static readonly Vector2 FangBadge = new(271, 405);
    private static readonly Vector2 ClawBadge = new(271, 371);
    private static readonly Vector4 FangColor = new(1.0f, 0.55f, 0.38f, 1.0f);
    private static readonly Vector4 ClawColor = new(0.40f, 0.78f, 0.96f, 1.0f);
    private DirectorFrame? result;
    private byte filter;

    public void Update(DirectorFrame? frame, bool inArena)
    {
        if (!inArena || frame?.Summary.Phase == "prep")
        {
            result = null;
            filter = 0;
            IsOpen = false;
        }
        else if (result == null && frame?.Scoreboard != null)
        {
            result = frame;
            IsOpen = true;
        }
    }

    public void Reopen() => IsOpen = result != null;

    public override void Draw()
    {
        if (result?.Scoreboard is not { } scoreboard) return;
        var summary = result.Summary;
        ImGui.TextUnformatted(summary.Phase switch
        {
            "fang" => "Fangs win",
            "claw" => "Claws win",
            _ => "Draw",
        });
        ImGui.SameLine();
        ImGui.TextDisabled($"·  {scoreboard.ElapsedSeconds / 60}:{scoreboard.ElapsedSeconds % 60:00}");
        ImGui.Spacing();
        textures.GetFromGame(ResultAtlas).TryGetWrap(out var atlas, out _);
        DrawTeam("Fangs", FangColor, summary.Fang, scoreboard.Rows.Where(row => row.Team == 1), atlas, FangBadge);
        DrawTeam("Claws", ClawColor, summary.Claw, scoreboard.Rows.Where(row => row.Team == 2), atlas, ClawBadge);
        ImGui.Separator();
        if (ImGui.RadioButton("All players", filter == 0)) filter = 0;
        ImGui.SameLine();
        if (ImGui.RadioButton("Fangs", filter == 1)) filter = 1;
        ImGui.SameLine();
        if (ImGui.RadioButton("Claws", filter == 2)) filter = 2;
        ImGui.Spacing();
        DrawPlayers(scoreboard.Rows);
        ImGui.Spacing();
        if (ImGui.Button("Leave arena")) Chat.Send("!feast leave");
    }

    private static void DrawTeam(string name, Vector4 color, int medals, IEnumerable<ScoreboardRow> rows,
        IDalamudTextureWrap? atlas, Vector2 badge)
    {
        var totals = rows.Aggregate((K: 0, D: 0, A: 0),
            (sum, row) => (sum.K + row.Knockouts, sum.D + row.Deaths, sum.A + row.Assists));
        if (atlas != null)
        {
            ImGui.Image(atlas.Handle, new Vector2(ImGui.GetTextLineHeight()),
                badge / AtlasSize, (badge + new Vector2(32)) / AtlasSize);
            ImGui.SameLine();
        }
        ImGui.TextColored(color, name);
        ImGui.SameLine();
        ImGui.TextUnformatted($"{medals} medals   ·   {totals.K}/{totals.D}/{totals.A} K/D/A");
    }

    private void DrawPlayers(IReadOnlyList<ScoreboardRow> rows)
    {
        const ImGuiTableFlags flags = ImGuiTableFlags.RowBg | ImGuiTableFlags.BordersInnerH | ImGuiTableFlags.SizingStretchProp;
        if (!ImGui.BeginTable("Players", 9, flags)) return;
        ImGui.TableSetupColumn("Job");
        ImGui.TableSetupColumn("Player", ImGuiTableColumnFlags.WidthStretch, 2.0f);
        ImGui.TableSetupColumn("World");
        ImGui.TableSetupColumn("Medals");
        ImGui.TableSetupColumn("K");
        ImGui.TableSetupColumn("D");
        ImGui.TableSetupColumn("A");
        ImGui.TableSetupColumn("Damage dealt");
        ImGui.TableSetupColumn("HP restored");
        ImGui.TableHeadersRow();
        var worlds = data.GetExcelSheet<World>();
        foreach (var row in rows.OrderBy(row => row.Team).ThenBy(row => row.Name))
        {
            if (filter != 0 && filter != row.Team) continue;
            ImGui.TableNextRow();
            if (ImGui.TableNextColumn())
            {
                var icon = textures.GetFromGameIcon(new GameIconLookup(62100u + row.Job, hiRes: true));
                if (icon.TryGetWrap(out var job, out _))
                {
                    ImGui.Image(job.Handle, new Vector2(ImGui.GetTextLineHeight()));
                    ImGui.SameLine();
                }
                ImGui.TextUnformatted(row.JobAbbreviation);
            }
            if (ImGui.TableNextColumn())
            {
                ImGui.PushStyleColor(ImGuiCol.Text, row.Team == 1 ? FangColor : ClawColor);
                ImGui.TextUnformatted(string.IsNullOrEmpty(row.Name) ? "—" : row.Name);
                ImGui.PopStyleColor();
            }
            var world = row.HomeWorld == 0 ? null : worlds.GetRowOrDefault(row.HomeWorld)?.Name.ExtractText();
            Cell(string.IsNullOrEmpty(world) ? "—" : world);
            Cell(row.Medals.ToString());
            Cell(row.Knockouts.ToString());
            Cell(row.Deaths.ToString());
            Cell(row.Assists.ToString());
            Cell(row.Damage.ToString("N0"));
            Cell(row.Healing.ToString("N0"));
        }
        ImGui.EndTable();
    }

    private static void Cell(string value)
    {
        if (ImGui.TableNextColumn()) ImGui.TextUnformatted(value);
    }
}
