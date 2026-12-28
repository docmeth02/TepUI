using System.Runtime.InteropServices;

namespace TepWinUI.Host;

/// <summary>What the button of a window in the taskbar shows: a badge over the icon, and that the app wants attention.</summary>
internal static class TepTaskbar
{
    private static ITaskbarList3? _taskbar;

    /// <summary>There is room for two characters.</summary>
    public static void SetBadge(nint window, string text)
    {
        var icon = text.Length > 0 ? MakeBadge(text.Length > 2 ? "…" : text, GetDpiForWindow(window)) : 0;
        try
        {
            if (_taskbar is null)
            {
                _taskbar = (ITaskbarList3)new TaskbarList();
                _taskbar.HrInit();
            }
            _taskbar.SetOverlayIcon(window, icon, text);
        }
        catch (COMException)
        {
            // Without a taskbar, such as in a kiosk.
        }
        finally
        {
            if (icon != 0) DestroyIcon(icon); // the taskbar has its own copy
        }
    }

    public static void Flash(nint window, bool untilInFront)
    {
        var info = new FlashInfo
        {
            Size = (uint)Marshal.SizeOf<FlashInfo>(), Window = window,
            Flags = untilInFront ? FlashTray | FlashUntilInFront : FlashTray, Count = untilInFront ? uint.MaxValue : 3,
        };
        FlashWindowEx(ref info);
    }

    /// <summary>White text on a red disc.</summary>
    private static nint MakeBadge(string text, uint dpi)
    {
        var size = GetSystemMetricsForDpi(SmallIconWidth, dpi);
        var header = new BitmapHeader { Size = (uint)Marshal.SizeOf<BitmapHeader>(), Width = size, Height = -size, Planes = 1, BitCount = 32 };
        var context = CreateCompatibleDC(0);
        var bitmap = CreateDIBSection(context, ref header, 0, out var bits, 0, 0);
        var mask = CreateBitmap(size, size, 1, 1, new byte[(size + 15) / 16 * 2 * size]);
        var font = CreateFont(-size * (text.Length > 1 ? 10 : 12) / 16, 0, 0, 0, 700, 0, 0, 0, 1, 0, 0, 4, 0, "Segoe UI");
        try
        {
            if (bits == 0) return 0;
            var (oldBitmap, oldFont) = (SelectObject(context, bitmap), SelectObject(context, font));
            SetTextColor(context, 0xFFFFFF);
            SetBkMode(context, 1);
            var area = new Rectangle { Right = size, Bottom = size };
            DrawText(context, text, text.Length, ref area, 0x1 | 0x4 | 0x20 | 0x100); // in the middle, on one line, not clipped
            GdiFlush();
            // GDI knows nothing of transparency: what it drew in white on black is how much of a pixel is text.
            var pixels = new int[size * size];
            Marshal.Copy(bits, pixels, 0, pixels.Length);
            var center = (size - 1) / 2.0;
            for (var index = 0; index < pixels.Length; index++)
            {
                var distance = Math.Sqrt(Math.Pow(index % size - center, 2) + Math.Pow(index / size - center, 2));
                var disc = Math.Clamp(size / 2.0 - distance, 0, 1);
                var letter = (pixels[index] >> 8 & 0xFF) / 255.0;
                int Channel(int value) => (int)Math.Round((value + (255 - value) * letter) * disc);
                pixels[index] = (int)Math.Round(255 * disc) << 24 | Channel(0xC4) << 16 | Channel(0x2B) << 8 | Channel(0x1C);
            }
            Marshal.Copy(pixels, 0, bits, pixels.Length);
            SelectObject(context, oldBitmap);
            SelectObject(context, oldFont);
            var icon = new IconInfo { IsIcon = 1, Mask = mask, Color = bitmap };
            return CreateIconIndirect(ref icon);
        }
        finally
        {
            DeleteObject(font);
            DeleteObject(mask);
            DeleteObject(bitmap);
            DeleteDC(context);
        }
    }

    private const int SmallIconWidth = 49;
    private const uint FlashTray = 2, FlashUntilInFront = 12;

    [StructLayout(LayoutKind.Sequential)]
    private struct FlashInfo { public uint Size; public nint Window; public uint Flags, Count, Timeout; }

    [StructLayout(LayoutKind.Sequential)]
    private struct Rectangle { public int Left, Top, Right, Bottom; }

    [StructLayout(LayoutKind.Sequential)]
    private struct IconInfo { public int IsIcon, X, Y; public nint Mask, Color; }

    [StructLayout(LayoutKind.Sequential)]
    private struct BitmapHeader
    {
        public uint Size;
        public int Width, Height;
        public ushort Planes, BitCount;
        public uint Compression, ImageSize;
        public int XPixelsPerMeter, YPixelsPerMeter;
        public uint ColorsUsed, ColorsImportant;
    }

    [DllImport("user32.dll")] private static extern bool FlashWindowEx(ref FlashInfo info);
    [DllImport("user32.dll")] private static extern uint GetDpiForWindow(nint window);
    [DllImport("user32.dll")] private static extern int GetSystemMetricsForDpi(int index, uint dpi);
    [DllImport("user32.dll")] private static extern nint CreateIconIndirect(ref IconInfo info);
    [DllImport("user32.dll")] private static extern bool DestroyIcon(nint icon);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern int DrawText(nint context, string text, int length, ref Rectangle area, uint format);
    [DllImport("gdi32.dll")] private static extern nint CreateCompatibleDC(nint context);
    [DllImport("gdi32.dll")] private static extern bool DeleteDC(nint context);
    [DllImport("gdi32.dll")] private static extern nint CreateDIBSection(nint context, ref BitmapHeader header, uint usage, out nint bits, nint section, uint offset);
    [DllImport("gdi32.dll")] private static extern nint CreateBitmap(int width, int height, uint planes, uint bitCount, byte[] bits);
    [DllImport("gdi32.dll")] private static extern nint SelectObject(nint context, nint item);
    [DllImport("gdi32.dll")] private static extern bool DeleteObject(nint item);
    [DllImport("gdi32.dll")] private static extern uint SetTextColor(nint context, uint color);
    [DllImport("gdi32.dll")] private static extern int SetBkMode(nint context, int mode);
    [DllImport("gdi32.dll")] private static extern bool GdiFlush();
    [DllImport("gdi32.dll", CharSet = CharSet.Unicode)]
    private static extern nint CreateFont(int height, int width, int escapement, int orientation, int weight, uint italic, uint underline,
        uint strikeOut, uint charSet, uint outPrecision, uint clipPrecision, uint quality, uint pitchAndFamily, string face);

    [ComImport, Guid("56FDF344-FD6D-11D0-958A-006097C9A090")]
    private class TaskbarList;

    [ComImport, Guid("EA1AFB91-9E28-4B86-90E9-9E9F8A5EEFAF"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface ITaskbarList3
    {
        void HrInit();
        void AddTab(nint window);
        void DeleteTab(nint window);
        void ActivateTab(nint window);
        void SetActiveAlt(nint window);
        void MarkFullscreenWindow(nint window, [MarshalAs(UnmanagedType.Bool)] bool isFullscreen);
        void SetProgressValue(nint window, ulong completed, ulong total);
        void SetProgressState(nint window, int flags);
        void RegisterTab(nint tab, nint window);
        void UnregisterTab(nint tab);
        void SetTabOrder(nint tab, nint before);
        void SetTabActive(nint tab, nint window, uint reserved);
        void ThumbBarAddButtons(nint window, uint count, nint buttons);
        void ThumbBarUpdateButtons(nint window, uint count, nint buttons);
        void ThumbBarSetImageList(nint window, nint images);
        void SetOverlayIcon(nint window, nint icon, [MarshalAs(UnmanagedType.LPWStr)] string description);
    }
}
