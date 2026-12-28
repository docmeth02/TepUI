using TepWinUI.Core;
using Windows.ApplicationModel.DataTransfer;
using Windows.Storage;

namespace TepWinUI.Host;

/// <summary>The system's share window over a window of the app.</summary>
internal static class TepSharing
{
    /// <summary>Opens the window. A test takes the place of the system's, which no program can look into.</summary>
    internal static Action<nint> Open { get; set; } = window => DataTransferManagerInterop.ShowShareUIForWindow(window);

    /// <summary>Whether this Windows reports a share window.</summary>
    public static bool IsSupported => DataTransferManager.IsSupported();

    // What each window offers: Windows asks for it a moment after its own window opens, and again if that is opened anew.
    private static readonly Dictionary<nint, SharedContent> Offers = [];

    public static void Share(nint window, IReadOnlyList<string> items)
    {
        if (window == 0 || SharedContent.From(items) is not { } content || !IsSupported) return;
        if (!Offers.ContainsKey(window))
        {
            DataTransferManagerInterop.GetForWindow(window).DataRequested += async (_, args) =>
            {
                if (!Offers.TryGetValue(window, out var offer)) return;
                var deferral = args.Request.GetDeferral();
                try { await FillAsync(args.Request, offer); }
                finally { deferral.Complete(); }
            };
        }
        Offers[window] = content;
        Open(window);
    }

    /// <summary>A window's handle can come back as another's.</summary>
    public static void Forget(nint window) => Offers.Remove(window);

    internal static SharedContent? OfferOf(nint window) => Offers.GetValueOrDefault(window);

    private static async Task FillAsync(DataRequest request, SharedContent offer)
    {
        var data = request.Data;
        data.Properties.Title = offer.Title;
        if (offer.Text is { } text) data.SetText(text);
        if (offer.WebLink is { } link) data.SetWebLink(link);
        if (offer.Files.Count == 0) return;
        try
        {
            var files = new List<IStorageItem>();
            foreach (var path in offer.Files) files.Add(await StorageFile.GetFileFromPathAsync(path));
            data.SetStorageItems(files);
        }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException or ArgumentException)
        {
            // The share window shows why, instead of a share without its files.
            request.FailWithDisplayText(error.Message);
        }
    }
}
