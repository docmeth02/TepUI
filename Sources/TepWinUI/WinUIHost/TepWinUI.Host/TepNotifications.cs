using System.Security.Cryptography;
using System.Text;
using Microsoft.UI.Dispatching;
using Microsoft.Windows.AppNotifications;
using Microsoft.Windows.AppNotifications.Builder;
using TepWinUI.Core;

namespace TepWinUI.Host;

/// <summary>Shows an app's notifications. Windows takes the app's name and icon from its .exe, or from its package.</summary>
internal static class TepNotifications
{
    private const string IdKey = "tepuiNotification";
    /// <summary>Windows takes 5 KB for the whole notification and shows only a few lines of it.</summary>
    private const int LongestTitle = 200, LongestText = 1000;

    private static bool? _isRegistered;
    private static Action<string>? _open;

    public static void Show(TepWinUINotification notification, Action<string> open)
    {
        _open = open;
        if (!Register()) return;
        try
        {
            var builder = new AppNotificationBuilder().AddArgument(IdKey, notification.Id).AddText(Cut(notification.Title, LongestTitle));
            if (notification.Subtitle.Length > 0) builder.AddText(Cut(notification.Subtitle, LongestTitle));
            if (notification.Body.Length > 0) builder.AddText(Cut(notification.Body, LongestText));
            if (!notification.PlaysSound) builder.MuteAudio();
            var shown = builder.BuildNotification();
            shown.Tag = Tag(notification.Id);
            AppNotificationManager.Default.Show(shown);
        }
        catch (Exception error)
        {
            Console.Error.WriteLine($"A notification could not be shown: {error.Message}");
        }
    }

    public static void Remove(IReadOnlyList<string> ids)
    {
        if (_isRegistered != true) return;
        foreach (var id in ids) _ = AppNotificationManager.Default.RemoveByTagAsync(Tag(id));
    }

    /// <summary>With the first notification: it tells Windows about the app, which one without any has no need for.</summary>
    private static bool Register()
    {
        if (_isRegistered is { } known) return known;
        try
        {
            var queue = DispatcherQueue.GetForCurrentThread();
            var manager = AppNotificationManager.Default;
            // Before registering, as otherwise each click would start another copy of the app.
            manager.NotificationInvoked += (_, args) =>
            {
                if (args.Arguments.TryGetValue(IdKey, out var id)) queue.TryEnqueue(() => _open?.Invoke(id));
            };
            manager.Register();
            AppDomain.CurrentDomain.ProcessExit += (_, _) => manager.Unregister();
            _isRegistered = true;
        }
        catch (Exception error)
        {
            Console.Error.WriteLine($"This PC shows no notifications of the app: {error.Message}");
            _isRegistered = false;
        }
        return _isRegistered.Value;
    }

    /// <summary>Not in the middle of a surrogate pair, which XML can't have.</summary>
    private static string Cut(string text, int length) =>
        text.Length <= length ? text : text[..(char.IsHighSurrogate(text[length - 1]) ? length - 1 : length)] + "…";

    /// <summary>The length of a tag is limited; that of a UUID is fine.</summary>
    private static string Tag(string id) => id.Length is > 0 and <= 36 ? id : Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(id)))[..32];
}
