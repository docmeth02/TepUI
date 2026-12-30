using System.Diagnostics;
using System.Runtime.InteropServices;
using Microsoft.Win32;
using TepWinUI.Core;

namespace TepWinUI.Host;

// @Environment(\.accessibilityReduceMotion) and its siblings, and \.dynamicTypeSize. Windows has no setting for bold text, and
// inverts colors without telling programs.
public abstract partial class TepWinUIApplication
{
    /// <summary>Reads what is set up. The harness puts its own here.</summary>
    internal static Func<TepAccessibilitySettings> ReadAccessibility { get; set; } = ReadSystemAccessibility;

    internal static Func<double> ReadTextScale { get; set; } = ReadSystemTextScale;

    private static (TepAccessibilitySettings, double)? _toldAccessibility;
    private static Windows.UI.ViewManagement.UISettings? _textSettings;

    /// <summary>Tells the app what is set up, if that is news. Windows sends every window WM_SETTINGCHANGE.</summary>
    internal static void SyncAccessibility()
    {
        var (settings, textScale) = (ReadAccessibility(), ReadTextScale());
        if ((settings, textScale) == _toldAccessibility) return;
        _toldAccessibility = (settings, textScale);
        TepWinUINativeBridge.SetAccessibility(settings, textScale);
        if (textScale == TextScale) return;
        TextScale = textScale;
        TextScaleChanged?.Invoke();
    }

    internal static bool HasScreenReader => (_toldAccessibility?.Item1 ?? ReadAccessibility()).HasFlag(TepAccessibilitySettings.ScreenReader);

    /// <summary>The person's size of text: 1 to 2.25.</summary>
    internal static double TextScale { get; private set; } = 1;

    /// <summary>The size that WinUI shows text of a size in: the larger it is, the less it grows.</summary>
    internal static double ShownTextSize(double size) =>
        TextScale == 1 ? size : size + Math.Max(0, 18 - Math.E * Math.Log(size)) * (TextScale - 1);

    /// <summary>For what WinUI gives a width that doesn't grow with its text.</summary>
    internal static event Action? TextScaleChanged;

    internal static double ReadSystemTextScale()
    {
        if (_textSettings is null)
        {
            _textSettings = new();
            var queue = Microsoft.UI.Dispatching.DispatcherQueue.GetForCurrentThread();
            _textSettings.TextScaleFactorChanged += (_, _) => queue.TryEnqueue(SyncAccessibility);
        }
        return _textSettings.TextScaleFactor;
    }

    internal static TepAccessibilitySettings ReadSystemAccessibility()
    {
        var settings = TepAccessibilitySettings.None;
        if ((SystemParametersInfoW(SPI_GETSCREENREADER, 0, out int reads, 0) && reads != 0) || IsNarratorRunning()) settings |= TepAccessibilitySettings.ScreenReader;
        if (SystemParametersInfoW(SPI_GETCLIENTAREAANIMATION, 0, out int animates, 0) && animates == 0) settings |= TepAccessibilitySettings.ReduceMotion;
        var contrast = new HIGHCONTRAST { Size = (uint)Marshal.SizeOf<HIGHCONTRAST>() };
        if (SystemParametersInfoW(SPI_GETHIGHCONTRAST, contrast.Size, ref contrast, 0) && (contrast.Flags & HCF_HIGHCONTRASTON) != 0) settings |= TepAccessibilitySettings.IncreaseContrast;
        return settings;
    }

    /// <summary>Narrator doesn't set the flag that other screen readers do. What it notes instead can outlive it.</summary>
    private static bool IsNarratorRunning()
    {
        if (Registry.GetValue(@"HKEY_CURRENT_USER\Software\Microsoft\Narrator\NoRoam", "RunningState", 0) is not int state || state == 0) return false;
        var running = Process.GetProcessesByName("Narrator");
        foreach (var process in running) process.Dispose();
        return running.Length > 0;
    }

    private const uint SPI_GETHIGHCONTRAST = 0x0042, SPI_GETSCREENREADER = 0x0046, SPI_GETCLIENTAREAANIMATION = 0x1042;
    private const uint HCF_HIGHCONTRASTON = 1;

    [StructLayout(LayoutKind.Sequential)]
    private struct HIGHCONTRAST
    {
        public uint Size;
        public uint Flags;
        public nint DefaultScheme;
    }

    [DllImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool SystemParametersInfoW(uint action, uint parameter, out int value, uint update);

    [DllImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool SystemParametersInfoW(uint action, uint parameter, ref HIGHCONTRAST value, uint update);
}
