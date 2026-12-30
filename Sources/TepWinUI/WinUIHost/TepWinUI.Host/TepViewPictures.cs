using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Runtime.InteropServices.WindowsRuntime;
using Microsoft.UI;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Controls.Primitives;
using Microsoft.UI.Xaml.Hosting;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Media.Imaging;
using TepWinUI.Core;

namespace TepWinUI.Host;

/// <summary>
/// Pictures of views, for ImageRenderer and the symbols of a Canvas. Swift asks for one in the middle of its work and
/// has to have it at once, while XAML draws one only as the UI thread goes on. So the thread goes on here, but
/// what the person does stays in its queue, and what the windows tell the app waits (<see cref="TepPictureTurns"/>).
/// </summary>
internal static class TepViewPictures
{
    /// <summary>For the views to get their sizes and images, and then for the drawing.</summary>
    private static readonly TimeSpan Most = TimeSpan.FromSeconds(2);

    /// <summary>Has Swift ask here.</summary>
    public static void AnswerSwift()
    {
        var queue = DispatcherQueue.GetForCurrentThread();
        TepWinUINativeBridge.SetPictureDrawer(Draw, calls => queue.TryEnqueue(() => calls()));
    }

    private static (byte[] Rgba, int Width, int Height)? Draw(ulong session, double? width, double? height, double scale)
    {
        using var surface = Surface.Take(scale);
        var drawing = new Drawing(surface);
        var task = drawing.RunAsync(session, width, height, scale);
        // Inside of a layout pass XAML draws nothing until that is over.
        if (!Wait(task)) Trace.WriteLine("TepUI: a view was not drawn in time.");
        drawing.End();
        return task.IsCompletedSuccessfully ? task.Result : null;
    }

    // MARK: Drawing

    /// <summary>The images that a picture still waits for. Null while none is drawn.</summary>
    private static HashSet<ImageSource>? _loading;

    internal static bool IsDrawing => _loading is not null;

    /// <summary>An image that is about to be shown. XAML loads it on its own time, and a picture has to wait for it.</summary>
    internal static void Expect(ImageSource source)
    {
        if (_loading is not { } loading) return;
        loading.Add(source);
        switch (source)
        {
            case SvgImageSource svg:
                svg.Opened += (_, _) => loading.Remove(source);
                svg.OpenFailed += (_, _) => loading.Remove(source);
                break;
            case BitmapImage bitmap:
                bitmap.ImageOpened += (_, _) => loading.Remove(source);
                bitmap.ImageFailed += (_, _) => loading.Remove(source);
                break;
            default:
                loading.Remove(source);
                break;
        }
    }

    private sealed class Drawing(Surface surface)
    {
        private readonly HashSet<ImageSource>? _outer = _loading;
        private readonly TepWinUIStore _store = new();
        private TepWinUIRenderer? _renderer;
        private TepWinUINativeBridge? _bridge;
        private bool _ended;

        public async Task<(byte[] Rgba, int Width, int Height)?> RunAsync(ulong session, double? width, double? height, double scale)
        {
            var images = _loading = [];
            _bridge = new TepWinUINativeBridge(session, _store);
            _renderer = new TepWinUIRenderer(_store, _bridge);
            var probes = new Grid { Visibility = Visibility.Collapsed };
            _renderer.AttachThemeProbeHost(probes);
            // Its background has the picture reach to the view's edges: it ends where nothing is drawn otherwise.
            var box = new Grid { HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, Background = new SolidColorBrush(Colors.Transparent) };
            var room = new Grid { RequestedTheme = ElementTheme.Light, Children = { box, probes } };
            if (width is { } w) room.Width = w;
            if (height is { } h) room.Height = h;
            void Show(UIElement? root)
            {
                box.Children.Clear();
                if (root is not null) box.Children.Add(root);
            }
            surface.Page.Children.Add(room); // before anything looks up a color of the theme
            _renderer.RootElementChanged += Show;
            _bridge.SyncInitialTree();
            Show(_renderer.CurrentRootElement);
            var clock = Stopwatch.StartNew();
            while (true)
            {
                if (box.Children.FirstOrDefault() is FrameworkElement root) (box.HorizontalAlignment, box.VerticalAlignment) = (root.HorizontalAlignment, root.VerticalAlignment);
                room.UpdateLayout();
                // A shape has this size if it is offered none.
                if (box is { HorizontalAlignment: HorizontalAlignment.Stretch, ActualWidth: 0 } && width is null) room.Width = 10;
                if (box is { VerticalAlignment: VerticalAlignment.Stretch, ActualHeight: 0 } && height is null) room.Height = 10;
                room.UpdateLayout();
                Grow(room, box, isWidth: true);
                Grow(room, box, isWidth: false);
                // A view that reads its size is complete some frames later. A new surface isn't live at once, nor has it its scale.
                var isReady = surface.Page.IsLoaded && Math.Abs(room.XamlRoot.RasterizationScale - scale) < 0.001 && !_renderer.HasUnsizedViews && images.Count == 0;
                if (isReady || clock.Elapsed > Most / 2 || _ended) break;
                await Task.Delay(4);
            }
            if (_ended || box.ActualWidth <= 0 || box.ActualHeight <= 0) return null;
            var bitmap = new RenderTargetBitmap();
            var density = scale / room.XamlRoot.RasterizationScale;
            if (Math.Abs(density - 1) < 0.001) await bitmap.RenderAsync(box);
            else await bitmap.RenderAsync(box, Pixels(box.ActualWidth), Pixels(box.ActualHeight));
            if (bitmap.PixelWidth == 0 || bitmap.PixelHeight == 0) return null;
            return (Rgba(await bitmap.GetPixelsAsync()), bitmap.PixelWidth, bitmap.PixelHeight);
            int Pixels(double points) => Math.Max((int)Math.Round(points * density), 1);
        }

        /// <summary>
        /// Gives a view that doesn't fit into what it is offered the room it needs. XAML would cut it off. What is still cut
        /// off then, as in a frame with a size of its own, is so without more room as well, and that is taken back.
        /// </summary>
        private static void Grow(Grid page, Grid box, bool isWidth)
        {
            var offered = isWidth ? page.Width : page.Height;
            if (double.IsNaN(offered)) return;
            var length = offered;
            for (var missing = Missing(box); missing > 0.1;)
            {
                Offer(length + missing);
                var rest = Missing(box);
                if (rest > missing * 0.9) break;
                (length, missing) = (length + missing, rest);
            }
            if (length > offered)
            {
                // Views beside one another share what is missing in whole points, which can leave one out.
                Offer(double.NaN);
                length = Math.Clamp(isWidth ? box.DesiredSize.Width : box.DesiredSize.Height, length, length + 1);
            }
            Offer(length);

            void Offer(double room)
            {
                if (isWidth) page.Width = room;
                else page.Height = room;
                page.UpdateLayout();
            }

            double Missing(DependencyObject element)
            {
                var most = 0.0;
                if (element is FrameworkElement view)
                {
                    if (view.Visibility == Visibility.Collapsed) return 0;
                    var (slot, margin) = (LayoutInformation.GetLayoutSlot(view), view.Margin);
                    most = isWidth ? view.ActualWidth + margin.Left + margin.Right - slot.Width : view.ActualHeight + margin.Top + margin.Bottom - slot.Height;
                }
                for (var i = 0; i < VisualTreeHelper.GetChildrenCount(element); i++) most = Math.Max(most, Missing(VisualTreeHelper.GetChild(element, i)));
                return most;
            }
        }

        public void End()
        {
            _ended = true;
            _loading = _outer;
            surface.Page.Children.Clear();
            _renderer?.CloseNativeViews();
            _bridge?.Dispose();
        }

        /// <summary>From blue, green and red that are multiplied with alpha.</summary>
        private static byte[] Rgba(Windows.Storage.Streams.IBuffer pixels)
        {
            var bytes = pixels.ToArray();
            for (var i = 0; i + 3 < bytes.Length; i += 4)
            {
                var alpha = bytes[i + 3];
                (bytes[i], bytes[i + 2]) = (bytes[i + 2], bytes[i]);
                if (alpha is 0 or 255) continue;
                for (var channel = i; channel < i + 3; channel++) bytes[channel] = (byte)Math.Min((bytes[channel] * 255 + alpha / 2) / alpha, 255);
            }
            return bytes;
        }
    }

    // MARK: A page that is never on the screen

    /// <summary>
    /// A XAML page in a window of its own that is never shown. An app draws before its first window is
    /// open, and while they are all minimized, when XAML draws nothing in them.
    /// </summary>
    private sealed class Surface : IDisposable
    {
        private static readonly Stack<Surface> Free = new();
        private readonly DesktopWindowXamlSource _source = new();
        private readonly nint _window;

        public Canvas Page { get; } = new();

        private Surface()
        {
            _window = CreateWindowExW(NoActivate | ToolWindow, "Static", null, Popup, 0, 0, 16, 16, 0, 0, 0, 0);
            _source.Initialize(Win32Interop.GetWindowIdFromWindow(_window));
            _source.Content = Page;
        }

        /// <summary>One that no picture is drawn on. A picture in a picture has another.</summary>
        public static Surface Take(double scale)
        {
            var surface = Free.TryPop(out var free) ? free : new Surface();
            // Texts and lines are drawn for the pixels that the picture has.
            surface._source.SiteBridge.OverrideScale = (float)scale;
            surface.Page.UpdateLayout();
            return surface;
        }

        public void Dispose() => Free.Push(this);

        private const uint NoActivate = 0x08000000, ToolWindow = 0x80, Popup = 0x80000000;

        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        private static extern nint CreateWindowExW(
            uint extendedStyle, string name, string? title, uint style, int x, int y, int width, int height, nint parent, nint menu, nint instance, nint data);
    }

    // MARK: Waiting

    /// <summary>
    /// The messages handled meanwhile: all but those of the mouse, keys, touch and pens, those that close a window, and
    /// timers, for the app's run loop has its turns with one.
    /// </summary>
    private static readonly (uint First, uint Last)[] Handled =
        [(0x0001, 0x000F), (0x0011, 0x009F), (0x00AE, 0x00FE), (0x0110, 0x0111), (0x0114, 0x01FF), (0x020F, 0x023F), (0x0258, 0xFFFF)];

    private const uint Quit = 0x0012, Remove = 1, AnyInput = 0x04FF;

    /// <summary>
    /// The messages of the keys wait until the picture is there. XAML draws no frame while one is in the queue, and after
    /// a keyboard shortcut those of the keys that go up are.
    /// </summary>
    private const uint FirstKey = 0x0100, LastKey = 0x0109;

    /// <summary>Whether the task ended in time.</summary>
    private static bool Wait(Task task)
    {
        var keys = new List<Message>();
        try { return Wait(task, keys); }
        finally
        {
            foreach (var key in keys) _ = PostMessageW(key.Window, key.Id, key.WParam, key.LParam);
        }
    }

    private static bool Wait(Task task, List<Message> keys)
    {
        var clock = Stopwatch.StartNew();
        while (!task.IsCompleted && clock.Elapsed < Most)
        {
            var any = false;
            while (PeekMessageW(out var key, 0, FirstKey, LastKey, Remove)) keys.Add(key);
            foreach (var (first, last) in Handled)
            {
                if (task.IsCompleted || !PeekMessageW(out var message, 0, first, last, Remove)) continue;
                if (message.Id == Quit)
                {
                    // For the app's own loop.
                    PostQuitMessage((int)message.WParam);
                    return false;
                }
                any = true;
                DispatchMessageW(ref message);
            }
            if (!any && !task.IsCompleted) _ = MsgWaitForMultipleObjectsEx(0, 0, 4, AnyInput, 0);
        }
        return task.IsCompleted;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct Message
    {
        public nint Window;
        public uint Id;
        public nint WParam, LParam;
        public uint Time;
        public int X, Y;
    }

    [DllImport("user32.dll")] private static extern bool PeekMessageW(out Message message, nint window, uint first, uint last, uint remove);
    [DllImport("user32.dll")] private static extern nint DispatchMessageW(ref Message message);
    [DllImport("user32.dll")] private static extern bool PostMessageW(nint window, uint id, nint wParam, nint lParam);
    [DllImport("user32.dll")] private static extern void PostQuitMessage(int code);
    [DllImport("user32.dll")] private static extern uint MsgWaitForMultipleObjectsEx(uint count, nint handles, uint milliseconds, uint wakeMask, uint flags);
}
