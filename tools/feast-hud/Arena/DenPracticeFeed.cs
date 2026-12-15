using Dalamud.Game.Chat;
using Dalamud.Plugin.Services;

namespace Kawari.FeastHud;

// The Den has no duty director. Poll for private action and gauge records
// and decode the notices with the same frame parser.
internal sealed class DenPracticeFeed : IDisposable
{
    private const string Prefix = "KFEASTDEN1|";
    private const string PollCommand = "!feast denhud";
    private readonly IClientState client;
    private readonly IChatGui chat;
    private readonly DirectorFrames frames = new();
    private long received, nextPoll;
    private bool InDen => client.IsLoggedIn && client.TerritoryType == FeastActionMenu.WolvesDen;

    public DenPracticeFeed(IClientState client, IChatGui chat)
    {
        this.client = client;
        this.chat = chat;
        chat.ChatMessage += OnChat;
    }

    public DirectorFrame? Update()
    {
        if (!InDen)
        {
            frames.Clear();
            received = 0;
            nextPoll = 0;
            return null;
        }
        long now = Environment.TickCount64;
        if (now >= nextPoll)
        {
            nextPoll = now + 500;
            Chat.Send(PollCommand);
        }
        return now - received < 2500 ? frames.Current : null;
    }

    private void OnChat(IHandleableChatMessage message)
    {
        if (!InDen) return;
        string text = message.Message.TextValue;
        // Our own poll, echoed back by servers that broadcast commands.
        if (text == PollCommand) { message.PreventOriginal(); return; }
        if (message.Sender.TextValue.Length != 0 || !text.StartsWith(Prefix, StringComparison.Ordinal))
            return;
        message.PreventOriginal();
        var hex = text.AsSpan(Prefix.Length);
        if (hex.Length is 0 or > 600 || hex.Length % 20 != 0) return;
        Span<byte> bytes = stackalloc byte[300];
        if (Convert.FromHexString(hex, bytes, out _, out int length) != System.Buffers.OperationStatus.Done)
            return;
        for (int offset = 0; offset < length; offset += 10)
            if (frames.Accept(bytes.Slice(offset, 10)))
                received = Environment.TickCount64;
    }

    public void Dispose() => chat.ChatMessage -= OnChat;
}
