using System.Diagnostics;
using System.Security.Cryptography;

namespace Kawari.FeastHud;

// Functions ClientStructs does not name, pinned per verified client executable.
// 7.57 addresses were matched from 7.51h2 through ClientStructs' address maps
// (same offsets from AgentPvPHeader, AgentActionDetail and AddonJobHud
// constructors, legacy director vtable shifted with its neighbours) and their
// entry bytes checked in the 7.57 executable.
// 7.58 addresses were matched from 7.57h1 the same way (ClientStructs maps for
// 2026.10.16 and 2026.11.03): PvPHeader functions keep their offsets from the
// agent constructor and pass the entry-byte checks; ActionDetailUpdate is
// AgentActionDetail's vtable slot 7 (AgentInterface.Update) and
// JobHudRequestedUpdate AddonJobHud's slot 52 (OnRequestedUpdate); the legacy
// director vtable moved -0x7770 with every neighbouring director vtable.
// 7.58h1 uses the same constructor offsets and vtable slots. The legacy
// vtable moved +0x860 with its neighbours, verified in the client constructor.
public sealed record NativeClient(string Version, int PvPHeaderRefresh, int PvPHeaderOpen,
    int LegacyDirectorVtable, int ActionDetailUpdate, int JobHudRequestedUpdate)
{
    private static readonly Dictionary<string, NativeClient> Known = new()
    {
        ["4236E770E673150E85F8D10BEAB2FC4834C82F86AAB8A555A9175439FC906A6D"] =
            new("7.51h2 / 2026.06.18", 0xD5C0A0, 0xD5C670, 0x234E100, 0xEE2530, 0x15A0210),
        ["46A52AB1DBE80B9A8D6C4D4531BF66693904200C5135FACACD053EF28A5DE14A"] =
            new("7.57h1 / 2026.10.16", 0xD62790, 0xD62D60, 0x23780E0, 0xEE93D0, 0x15AB770),
        ["CEB4260B2574476ACF72E7B6105D0A4F8D1BD78B4E7CAB5D8115C453F2F39339"] =
            new("7.58 / 2026.11.03", 0xD625F0, 0xD62BC0, 0x2370970, 0xEE8EF0, 0x15AB650),
        ["7CD1FED8AC63EEF70C9E1B0F112527D05CEAE39A5DAD747FE1112C98A44E9BE6"] =
            new("7.58h1 / 2026.11.25", 0xD63560, 0xD63B30, 0x23711D0, 0xEE9DC0, 0x15AC570),
    };
    private static NativeClient? current;

    public static NativeClient? ForHash(string sha256) => Known.GetValueOrDefault(sha256);

    // Hashes the running executable once; unknown builds get no native hooks.
    public static NativeClient Current
    {
        get
        {
            if (current != null) return current;
            using var file = File.OpenRead(Process.GetCurrentProcess().MainModule!.FileName);
            var hash = Convert.ToHexString(SHA256.HashData(file));
            return current = ForHash(hash) ?? throw new InvalidOperationException(
                $"Feast native UI does not know this client executable ({hash[..12]}). Supported: "
                + string.Join(", ", Known.Values.Select(c => c.Version)) + ".");
        }
    }
}
