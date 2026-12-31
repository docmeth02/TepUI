using System.Runtime.InteropServices;

namespace TepWinUI.Host;

/// <summary>
/// An icon in the taskbar's notification area, with a menu of Windows' own: it opens beside the icon, also while the app's
/// windows are minimized, and the arrow keys and screen readers work in it.
/// </summary>
internal sealed class TepTrayIcon : IDisposable
{
    internal sealed record Row(string Title, bool IsEnabled = true, bool IsOn = false, bool IsLine = false, bool IsChoice = false,
        Action? Choose = null, IReadOnlyList<Row>? Rows = null);

    /// <summary>Those that show now.</summary>
    internal static IReadOnlyCollection<TepTrayIcon> Shown => s_icons.Values;

    private static readonly Dictionary<uint, TepTrayIcon> s_icons = new();
    private static readonly WindowProc s_proc = Hear;
    private static nint s_window;
    private static uint s_taskbarCreated;
    private static uint s_lastId;

    private readonly uint _id = ++s_lastId;
    private nint _icon;
    private string? _glyph;
    private bool _isLight;
    private int _size;

    internal string Title { get; private set; } = string.Empty;
    /// <summary>What a click on the icon does instead of opening the menu.</summary>
    internal Action? Clicked { get; set; }
    /// <summary>What is in the menu, asked for as it opens.</summary>
    internal Func<IReadOnlyList<Row>> Rows { get; set; } = () => Array.Empty<Row>();

    /// <summary>With a symbol (a character of Windows' icon font), or else the program's icon.</summary>
    internal void Show(string title, string? glyph)
    {
        var isNew = !s_icons.ContainsKey(_id);
        if (!isNew && title == Title && glyph == _glyph) return;
        (Title, _glyph) = (title, glyph);
        Window();
        Draw();
        s_icons[_id] = this;
        Tell(isNew ? NIM_ADD : NIM_MODIFY);
    }

    public void Dispose()
    {
        if (!s_icons.Remove(_id)) return;
        var data = Data(0);
        Shell_NotifyIconW(NIM_DELETE, ref data);
        if (_icon != 0) DestroyIcon(_icon);
        _icon = 0;
    }

    /// <summary>Whether Windows has it, in the taskbar or behind its arrow.</summary>
    internal bool IsInTaskbar
    {
        get
        {
            var id = new Identifier { Size = Marshal.SizeOf<Identifier>(), Window = s_window, Id = _id };
            return Shell_NotifyIconGetRect(ref id, out _) == 0;
        }
    }

    /// <summary>What Windows sends for a click with the left or the right button.</summary>
    internal void Click(bool isRight) => PostMessageW(s_window, Callback, 0, (nint)((_id << 16) | (isRight ? WM_CONTEXTMENU : NIN_SELECT)));

    private void Tell(uint what)
    {
        var data = Data(NIF_MESSAGE | NIF_ICON | NIF_TIP | NIF_SHOWTIP);
        Shell_NotifyIconW(what, ref data);
        if (what != NIM_ADD) return;
        data.Version = 4;
        Shell_NotifyIconW(NIM_SETVERSION, ref data);
    }

    private NotifyData Data(uint flags) => new()
    {
        Size = Marshal.SizeOf<NotifyData>(), Window = s_window, Id = _id, Flags = flags, Message = Callback, Icon = _icon,
        Tip = Title.Length > 127 ? Title[..127] : Title, Info = string.Empty, InfoTitle = string.Empty,
    };

    private void Draw()
    {
        var old = _icon;
        _isLight = TaskbarIsLight();
        _size = Math.Max(16, GetSystemMetricsForDpi(SM_CXSMICON, GetDpiForSystem()));
        _icon = _glyph is { Length: > 0 } glyph ? DrawGlyph(glyph, _size, _isLight) : 0;
        if (_icon == 0) _icon = LoadImageW(GetModuleHandleW(null), 32512, 1, _size, _size, 0);
        if (_icon == 0) _icon = CopyIcon(LoadIconW(0, 32512)); // a program without an icon: that of Windows
        if (old != 0) DestroyIcon(old);
    }

    private static bool TaskbarIsLight() =>
        Microsoft.Win32.Registry.GetValue(@"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize", "SystemUsesLightTheme", 0) is 1;

    private void Open(int x, int y)
    {
        var chosen = new List<Row>();
        var menu = Make(Rows(), chosen);
        // Without these two the menu would stay when the person clicks elsewhere.
        SetForegroundWindow(s_window);
        var id = TrackPopupMenuEx(menu, TPM_RETURNCMD | TPM_RIGHTBUTTON | (GetSystemMetrics(SM_MENUDROPALIGNMENT) != 0 ? TPM_RIGHTALIGN : 0), x, y, s_window, 0);
        PostMessageW(s_window, 0, 0, 0);
        DestroyMenu(menu); // and the menus in it
        if (id > 0 && id <= chosen.Count) chosen[id - 1].Choose?.Invoke();
    }

    private static nint Make(IReadOnlyList<Row> rows, List<Row> chosen)
    {
        var menu = CreatePopupMenu();
        foreach (var row in rows)
        {
            if (row.IsLine)
            {
                AppendMenuW(menu, MF_SEPARATOR, 0, null);
                continue;
            }
            var title = row.Title.Replace("&", "&&"); // else the letter after it would be underlined
            var flags = (row.IsEnabled ? 0 : MF_GRAYED) | (row.IsOn ? MF_CHECKED : 0);
            if (row.Rows is { } inner)
            {
                AppendMenuW(menu, flags | MF_POPUP, Make(inner, chosen), title);
                continue;
            }
            chosen.Add(row);
            AppendMenuW(menu, flags, chosen.Count, title);
            if (row is { IsChoice: true, IsOn: true }) CheckMenuRadioItem(menu, (uint)chosen.Count, (uint)chosen.Count, (uint)chosen.Count, 0);
        }
        return menu;
    }

    /// <summary>The hidden window that hears of the clicks. Not a message-only one, which isn't told that the taskbar is new.</summary>
    private static void Window()
    {
        if (s_window != 0) return;
        s_taskbarCreated = RegisterWindowMessageW("TaskbarCreated");
        var type = new WindowClass { Proc = Marshal.GetFunctionPointerForDelegate(s_proc), Instance = GetModuleHandleW(null), Name = "TepUITrayIcons" };
        RegisterClassW(ref type);
        s_window = CreateWindowExW(WS_EX_TOOLWINDOW, "TepUITrayIcons", string.Empty, WS_POPUP, 0, 0, 0, 0, 0, 0, GetModuleHandleW(null), 0);
    }

    private static nint Hear(nint window, uint message, nint wParam, nint lParam)
    {
        if (message == Callback && s_icons.TryGetValue((uint)(lParam >> 16) & 0xFFFF, out var icon))
        {
            var what = (uint)lParam & 0xFFFF;
            if (what is WM_CONTEXTMENU or NIN_SELECT or NIN_KEYSELECT)
            {
                if (what != WM_CONTEXTMENU && icon.Clicked is { } clicked) clicked();
                else icon.Open((short)(wParam & 0xFFFF), (short)((wParam >> 16) & 0xFFFF));
            }
            return 0;
        }
        if (message == s_taskbarCreated && message != 0) // Explorer has started again, and knows none of them
        {
            foreach (var each in s_icons.Values) each.Tell(NIM_ADD);
        }
        else if (message is WM_SETTINGCHANGE or WM_DISPLAYCHANGE)
        {
            var isLight = TaskbarIsLight();
            var size = Math.Max(16, GetSystemMetricsForDpi(SM_CXSMICON, GetDpiForSystem()));
            foreach (var each in s_icons.Values.Where(i => i._isLight != isLight || i._size != size))
            {
                each.Draw();
                each.Tell(NIM_MODIFY);
            }
        }
        return DefWindowProcW(window, message, wParam, lParam);
    }

    /// <summary>The symbol in the color of the taskbar's own ones: black on a light one, white on a dark one.</summary>
    private static nint DrawGlyph(string glyph, int size, bool isLight)
    {
        var screen = CreateCompatibleDC(0);
        var info = new BitmapInfo { Size = 40, Width = size, Height = -size, Planes = 1, Bits = 32 };
        var bitmap = CreateDIBSection(screen, ref info, 0, out var bits, 0, 0);
        var font = CreateFontW(-size, 0, 0, 0, 400, 0, 0, 0, 1, 0, 0, 4 /* ANTIALIASED_QUALITY: gray, not colored edges */, 0, Environment.OSVersion.Version.Build >= 22000 ? "Segoe Fluent Icons" : "Segoe MDL2 Assets");
        if (screen == 0 || bitmap == 0 || font == 0) return 0;
        var (oldBitmap, oldFont) = (SelectObject(screen, bitmap), SelectObject(screen, font));
        SetTextColor(screen, 0xFFFFFF);
        SetBkMode(screen, 1);
        var box = new Rect { Right = size, Bottom = size };
        DrawTextW(screen, glyph, -1, ref box, 0x1 | 0x4 | 0x20 | 0x800 /* centered both ways, one line, no prefix */);
        GdiFlush();
        var pixels = new byte[size * size * 4];
        Marshal.Copy(bits, pixels, 0, pixels.Length);
        for (var i = 0; i < pixels.Length; i += 4)
        {
            var cover = pixels[i + 1];
            var color = isLight ? (byte)0 : (byte)255;
            (pixels[i], pixels[i + 1], pixels[i + 2], pixels[i + 3]) = (color, color, color, cover);
        }
        Marshal.Copy(pixels, 0, bits, pixels.Length);
        SelectObject(screen, oldBitmap);
        SelectObject(screen, oldFont);
        var mask = CreateBitmap(size, size, 1, 1, 0);
        var both = new IconInfo { IsIcon = 1, Mask = mask, Color = bitmap };
        var icon = CreateIconIndirect(ref both);
        DeleteObject(mask);
        DeleteObject(bitmap);
        DeleteObject(font);
        DeleteDC(screen);
        return icon;
    }

    private const uint Callback = 0x8000 + 71; // WM_APP and on
    private const uint NIM_ADD = 0, NIM_MODIFY = 1, NIM_DELETE = 2, NIM_SETVERSION = 4;
    private const uint NIF_MESSAGE = 1, NIF_ICON = 2, NIF_TIP = 4, NIF_SHOWTIP = 0x80;
    private const uint NIN_SELECT = 0x400, NIN_KEYSELECT = 0x401, WM_CONTEXTMENU = 0x7B, WM_SETTINGCHANGE = 0x1A, WM_DISPLAYCHANGE = 0x7E;
    private const uint MF_GRAYED = 1, MF_CHECKED = 8, MF_POPUP = 0x10, MF_SEPARATOR = 0x800;
    private const uint TPM_RETURNCMD = 0x100, TPM_RIGHTBUTTON = 2, TPM_RIGHTALIGN = 8;
    private const uint WS_POPUP = 0x80000000, WS_EX_TOOLWINDOW = 0x80;
    private const int SM_CXSMICON = 49, SM_MENUDROPALIGNMENT = 40;

    private delegate nint WindowProc(nint window, uint message, nint wParam, nint lParam);

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct NotifyData
    {
        public int Size; public nint Window; public uint Id, Flags, Message; public nint Icon;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string Tip;
        public uint State, StateMask;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 256)] public string Info;
        public uint Version;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 64)] public string InfoTitle;
        public uint InfoFlags; public Guid Item; public nint BalloonIcon;
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct WindowClass { public uint Style; public nint Proc; public int ClassExtra, WindowExtra; public nint Instance, Icon, Cursor, Background; public string? Menu; public string Name; }
    [StructLayout(LayoutKind.Sequential)] private struct Identifier { public int Size; public nint Window; public uint Id; public Guid Item; }
    [StructLayout(LayoutKind.Sequential)] private struct Rect { public int Left, Top, Right, Bottom; }
    [StructLayout(LayoutKind.Sequential)] private struct BitmapInfo { public int Size, Width, Height; public short Planes, Bits; public int Compression, ImageSize, X, Y, Used, Important, Colors; }
    [StructLayout(LayoutKind.Sequential)] private struct IconInfo { public int IsIcon, X, Y; public nint Mask, Color; }

    [DllImport("shell32", CharSet = CharSet.Unicode)] private static extern bool Shell_NotifyIconW(uint what, ref NotifyData data);
    [DllImport("shell32")] private static extern int Shell_NotifyIconGetRect(ref Identifier id, out Rect place);
    [DllImport("user32", CharSet = CharSet.Unicode)] private static extern uint RegisterWindowMessageW(string name);
    [DllImport("user32", CharSet = CharSet.Unicode)] private static extern ushort RegisterClassW(ref WindowClass type);
    [DllImport("user32", CharSet = CharSet.Unicode)] private static extern nint CreateWindowExW(uint extended, string type, string title, uint style, int x, int y, int width, int height, nint parent, nint menu, nint instance, nint data);
    [DllImport("user32")] private static extern nint DefWindowProcW(nint window, uint message, nint wParam, nint lParam);
    [DllImport("user32")] private static extern bool PostMessageW(nint window, uint message, nint wParam, nint lParam);
    [DllImport("user32")] private static extern bool SetForegroundWindow(nint window);
    [DllImport("user32")] private static extern nint CreatePopupMenu();
    [DllImport("user32")] private static extern bool DestroyMenu(nint menu);
    [DllImport("user32", CharSet = CharSet.Unicode)] private static extern bool AppendMenuW(nint menu, uint flags, nint id, string? title);
    [DllImport("user32")] private static extern bool CheckMenuRadioItem(nint menu, uint first, uint last, uint check, uint flags);
    [DllImport("user32")] private static extern int TrackPopupMenuEx(nint menu, uint flags, int x, int y, nint window, nint options);
    [DllImport("user32")] private static extern int GetSystemMetrics(int which);
    [DllImport("user32")] private static extern int GetSystemMetricsForDpi(int which, uint dpi);
    [DllImport("user32")] private static extern uint GetDpiForSystem();
    [DllImport("user32", CharSet = CharSet.Unicode)] private static extern nint LoadImageW(nint module, nint name, uint type, int width, int height, uint flags);
    [DllImport("user32")] private static extern nint LoadIconW(nint module, nint name);
    [DllImport("user32")] private static extern nint CopyIcon(nint icon);
    [DllImport("user32")] private static extern bool DestroyIcon(nint icon);
    [DllImport("user32")] private static extern nint CreateIconIndirect(ref IconInfo info);
    [DllImport("user32", CharSet = CharSet.Unicode)] private static extern int DrawTextW(nint screen, string text, int length, ref Rect box, uint format);
    [DllImport("kernel32", CharSet = CharSet.Unicode)] private static extern nint GetModuleHandleW(string? name);
    [DllImport("gdi32")] private static extern nint CreateCompatibleDC(nint screen);
    [DllImport("gdi32")] private static extern bool DeleteDC(nint screen);
    [DllImport("gdi32")] private static extern nint CreateDIBSection(nint screen, ref BitmapInfo info, uint usage, out nint bits, nint section, uint offset);
    [DllImport("gdi32")] private static extern nint CreateBitmap(int width, int height, uint planes, uint bits, nint data);
    [DllImport("gdi32", CharSet = CharSet.Unicode)] private static extern nint CreateFontW(int height, int width, int escapement, int orientation, int weight, uint italic, uint underline, uint strikeOut, uint charSet, uint outPrecision, uint clipPrecision, uint quality, uint pitch, string face);
    [DllImport("gdi32")] private static extern nint SelectObject(nint screen, nint thing);
    [DllImport("gdi32")] private static extern bool DeleteObject(nint thing);
    [DllImport("gdi32")] private static extern uint SetTextColor(nint screen, uint color);
    [DllImport("gdi32")] private static extern int SetBkMode(nint screen, int mode);
    [DllImport("gdi32")] private static extern bool GdiFlush();
}
