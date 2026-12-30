using System.Diagnostics;
using System.Runtime.InteropServices.WindowsRuntime;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Automation.Peers;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Media.Imaging;
using Windows.Foundation;
using Windows.Graphics.Imaging;
using Windows.Storage.Streams;
using Windows.UI;
using TepWinUI.Core;

namespace TepWinUI.Host;

/// <summary>Where a picture comes from: an address, or encoded data in base 64.</summary>
internal readonly record struct TepPictureSource(string? Location, string? Data)
{
    public bool IsSvg => Data is null && Location?.EndsWith(".svg", StringComparison.OrdinalIgnoreCase) == true;

    /// <summary>
    /// Gives the pixels to <paramref name="then"/>, later, or at once while a picture of a view is drawn. Nothing comes of
    /// what can't be read.
    /// </summary>
    public void Read(Action<TepPixels> then)
    {
        var source = this;
        var reading = Task.Run(() => source.DecodeAsync());
        if (TepViewPictures.IsDrawing)
        {
            if (reading.GetAwaiter().GetResult() is { } now) then(now);
            return;
        }
        var queue = DispatcherQueue.GetForCurrentThread();
        reading.ContinueWith(done => { if (done.Result is { } pixels) queue.TryEnqueue(() => then(pixels)); }, TaskScheduler.Default);
    }

    private async Task<TepPixels?> DecodeAsync()
    {
        try
        {
            using IRandomAccessStream stream = Data is not null ? new MemoryStream(Convert.FromBase64String(Data)).AsRandomAccessStream()
                : new Uri(Location!) is { IsFile: true } file ? File.OpenRead(file.LocalPath).AsRandomAccessStream()
                : await RandomAccessStreamReference.CreateFromUri(new Uri(Location!)).OpenReadAsync();
            var decoder = await BitmapDecoder.CreateAsync(stream);
            var pixels = await decoder.GetPixelDataAsync(BitmapPixelFormat.Bgra8, BitmapAlphaMode.Premultiplied, new BitmapTransform(),
                ExifOrientationMode.RespectExifOrientation, ColorManagementMode.ColorManageToSRgb);
            return new(pixels.DetachPixelData(), (int)decoder.OrientedPixelWidth, (int)decoder.OrientedPixelHeight);
        }
        catch (Exception e) // an address that isn't there, a file that is no picture
        {
            Trace.WriteLine($"TepUI: a picture can't be read: {e.Message}");
            return null;
        }
    }

    public static WriteableBitmap Bitmap(TepPixels pixels)
    {
        var bitmap = new WriteableBitmap(pixels.Width, pixels.Height);
        pixels.Bgra.CopyTo(bitmap.PixelBuffer);
        return bitmap;
    }
}

/// <summary>The foreground color where an element is, as a symbol would have it: the app's, or that of the button or page around it.</summary>
internal sealed class TepForeground
{
    private readonly FrameworkElement _element;
    private readonly Action _changed;
    private (DependencyObject Element, DependencyProperty Property, long Token)? _around;
    private Brush? _own;

    public TepForeground(FrameworkElement element, Action changed)
    {
        (_element, _changed) = (element, changed);
        element.Loaded += (_, _) => { Follow(); Update(); };
        element.Unloaded += (_, _) => LetGo();
        element.ActualThemeChanged += (_, _) => Update();
        if (element.IsLoaded) Follow();
        Color = Now();
    }

    public Color Color { get; private set; }

    public void Set(Brush? own)
    {
        _own = own;
        Update();
    }

    private void Update()
    {
        var now = Now();
        if (now == Color) return;
        Color = now;
        _changed();
    }

    private Color Now()
    {
        var brush = _own ?? _around?.Element.GetValue(_around.Value.Property) as Brush
            ?? TepWinUIRenderer.ThemeBrush("TextFillColorPrimaryBrush", _element.ActualTheme);
        var (color, opacity) = brush switch
        {
            SolidColorBrush solid => (solid.Color, solid.Opacity),
            GradientBrush { GradientStops.Count: > 0 } gradient => (gradient.GradientStops[0].Color, gradient.Opacity),
            _ => (Microsoft.UI.Colors.Gray, 1.0),
        };
        return Color.FromArgb((byte)Math.Round(color.A * opacity), color.R, color.G, color.B);
    }

    private void Follow()
    {
        LetGo();
        for (var parent = VisualTreeHelper.GetParent(_element); parent is not null; parent = VisualTreeHelper.GetParent(parent))
        {
            var property = parent switch { ContentPresenter => ContentPresenter.ForegroundProperty, Control => Control.ForegroundProperty, _ => null };
            if (property is null) continue;
            _around = (parent, property, parent.RegisterPropertyChangedCallback(property, (_, _) => Update()));
            return;
        }
    }

    private void LetGo()
    {
        if (_around is { } around) around.Element.UnregisterPropertyChangedCallback(around.Property, around.Token);
        _around = null;
    }
}

/// <summary>What a template image shows in an <see cref="Image"/>: the picture's shape in the foreground color.</summary>
internal sealed class TepTemplateImage
{
    private static readonly DependencyProperty Own = DependencyProperty.RegisterAttached("Template", typeof(object), typeof(TepTemplateImage), new PropertyMetadata(null));

    private readonly Image _image;
    private readonly TepForeground _foreground;
    private TepPictureSource _source;
    private TepPixels? _pixels;
    private bool _isShown = true;

    private TepTemplateImage(Image image)
    {
        _image = image;
        _foreground = new(image, Draw);
    }

    public static void Show(Image image, TepPictureSource source, Brush? foreground)
    {
        if (image.GetValue(Own) is not TepTemplateImage template)
        {
            template = new(image);
            image.SetValue(Own, template);
        }
        var isNew = !template._isShown || template._source != source;
        template._isShown = true;
        template._foreground.Set(foreground);
        if (!isNew) return;
        image.Tag = null; // so that it is loaded again as an original
        template._source = source;
        template._pixels = null;
        if (source.IsSvg) template.Draw();
        else if (source is not (null, null))
        {
            source.Read(pixels =>
            {
                if (template._source != source) return;
                template._pixels = pixels;
                template.Draw();
            });
        }
    }

    /// <summary>The image shows its own colors again.</summary>
    public static void Stop(Image image)
    {
        if (image.GetValue(Own) is TepTemplateImage template) template._isShown = false;
    }

    private void Draw()
    {
        if (!_isShown) return;
        var color = _foreground.Color;
        if (_pixels is { } pixels) _image.Source = TepPictureSource.Bitmap(pixels.Tinted(color.R, color.G, color.B, color.A / 255.0));
        else if (_source.IsSvg && Uri.TryCreate(_source.Location, UriKind.Absolute, out var uri))
        {
            string? colored = null;
            try
            {
                if (uri.IsFile) colored = SvgStyles.Colored(File.ReadAllText(uri.LocalPath), $"#{color.R:X2}{color.G:X2}{color.B:X2}", color.A / 255.0);
            }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException)
            {
                // Left to SvgImageSource, which reports the file it can't open.
            }
            var source = colored is null ? new SvgImageSource(uri) : new SvgImageSource();
            if (colored is not null) _ = source.SetSourceAsync(new MemoryStream(System.Text.Encoding.UTF8.GetBytes(colored)).AsRandomAccessStream());
            TepViewPictures.Expect(source);
            _image.Source = source;
        }
    }
}

/// <summary>
/// A resizable image with caps or tiles, or with sharp pixels. WinUI only stretches pictures, and always smoothly, so
/// this draws one for each size.
/// </summary>
internal sealed class TepDrawnPicture : Panel
{
    /// <summary>What is larger is drawn with fewer pixels and stretched.</summary>
    private const int MostPixels = 4096;

    private readonly Image _image = new() { Stretch = Stretch.Fill };
    private readonly TepForeground _foreground;
    private TepPictureSource _source;
    private TepPixels? _pixels;
    private TepImageResizing _resizing = new();
    private (double Width, double Height)? _pointSize;
    private string? _contentMode;
    private bool _isSharp, _isTemplate;
    /// <summary>The size and scale it is drawn for. Null when it has to be drawn anew.</summary>
    private (int, int, double)? _drawn;
    /// <summary>While its size changes, one that takes longer than this to draw is stretched until the size rests.</summary>
    private static readonly TimeSpan Quick = TimeSpan.FromMilliseconds(8);
    private TimeSpan _took;
    private DispatcherQueueTimer? _rest;
    /// <summary>Whether it shows a drawing for another size.</summary>
    internal bool IsStretched { get; private set; }

    public TepDrawnPicture()
    {
        FlowDirection = FlowDirection.LeftToRight;
        _foreground = new(this, () => { if (_isTemplate) DrawAgain(); });
        AutomationProperties.SetAccessibilityView(_image, AccessibilityView.Raw);
        Children.Add(_image);
        Unloaded += (_, _) => _rest?.Stop();
        Loaded += (_, _) => { if (IsStretched) DrawAgain(); };
    }

    public void Show(TepPictureSource source, TepWinUIWidgetNode node, string? contentMode, Brush? foreground)
    {
        _foreground.Set(foreground);
        (double, double)? size = node.ImagePointWidth is double w && node.ImagePointHeight is double h ? (w, h) : null;
        Set(node.ImageResizing ?? new(), size, contentMode, node.ImageIsSharp, node.IsTemplateImage);
        if (source == _source) return;
        _source = source;
        if (source is (null, null)) return;
        source.Read(pixels =>
        {
            if (_source == source) Show(pixels);
        });
    }

    internal void Set(TepImageResizing resizing, (double, double)? pointSize = null, string? contentMode = null, bool isSharp = false, bool isTemplate = false)
    {
        var look = (resizing, pointSize, contentMode, isSharp, isTemplate);
        if (look == (_resizing, _pointSize, _contentMode, _isSharp, _isTemplate)) return;
        (_resizing, _pointSize, _contentMode, _isSharp, _isTemplate) = look;
        DrawAgain();
    }

    internal void Show(TepPixels pixels)
    {
        _pixels = pixels;
        DrawAgain();
    }

    private void DrawAgain()
    {
        _drawn = null;
        InvalidateMeasure();
        InvalidateArrange();
    }

    /// <summary>How many of the image's pixels are a point.</summary>
    private double OwnDensity => _pixels is { } pixels && _pointSize is { Width: > 0 } size ? pixels.Width / size.Width : 1;

    private Size OwnSize => _pointSize is { } size ? new(size.Width, size.Height) : _pixels is { } pixels ? new(pixels.Width, pixels.Height) : new(0, 0);

    /// <summary>The size of the image in <paramref name="room"/>, and all of it with "fill" even if that is more.</summary>
    private Size SizeIn(Size room)
    {
        var own = OwnSize;
        double across = room.Width / own.Width, down = room.Height / own.Height;
        if (_contentMode is not ("fit" or "fill") || own.Width <= 0 || own.Height <= 0)
            return new(double.IsFinite(room.Width) ? room.Width : own.Width, double.IsFinite(room.Height) ? room.Height : own.Height);
        var zoom = !double.IsFinite(across) ? double.IsFinite(down) ? down : 1 : !double.IsFinite(down) ? across
            : _contentMode == "fit" ? Math.Min(across, down) : Math.Max(across, down);
        return new(own.Width * zoom, own.Height * zoom);
    }

    protected override Size MeasureOverride(Size availableSize)
    {
        var size = SizeIn(availableSize);
        _image.Measure(size);
        return new(Math.Min(size.Width, availableSize.Width), Math.Min(size.Height, availableSize.Height));
    }

    protected override Size ArrangeOverride(Size finalSize)
    {
        var size = SizeIn(finalSize);
        var place = new Rect((finalSize.Width - size.Width) / 2, (finalSize.Height - size.Height) / 2, size.Width, size.Height);
        _image.Clip = place.X < 0 || place.Y < 0 ? new RectangleGeometry { Rect = new(-place.X, -place.Y, finalSize.Width, finalSize.Height) } : null;
        Draw(size);
        _image.Arrange(place);
        return finalSize;
    }

    private void Draw(Size size)
    {
        if (_pixels is not { } pixels || size.Width <= 0 || size.Height <= 0) return;
        var density = Math.Min(XamlRoot?.RasterizationScale ?? 1, MostPixels / Math.Max(size.Width, size.Height));
        var (width, height) = (Math.Max(1, (int)Math.Round(size.Width * density)), Math.Max(1, (int)Math.Round(size.Height * density)));
        if (_drawn == (width, height, density))
        {
            _rest?.Stop();
            IsStretched = false;
            return;
        }
        if (_drawn is not null && _took > Quick)
        {
            if (_rest is null)
            {
                _rest = DispatcherQueue.CreateTimer();
                (_rest.Interval, _rest.IsRepeating) = (TimeSpan.FromMilliseconds(120), false);
                _rest.Tick += (_, _) => DrawAgain();
            }
            _rest.Start(); // from the beginning
            IsStretched = true;
            return;
        }
        _rest?.Stop();
        IsStretched = false;
        _drawn = (width, height, density);
        var clock = Stopwatch.StartNew();
        var drawn = _resizing.Draw(pixels, OwnDensity, width, height, density, _isSharp);
        if (_isTemplate) drawn = drawn.Tinted(_foreground.Color.R, _foreground.Color.G, _foreground.Color.B, _foreground.Color.A / 255.0);
        _image.Source = TepPictureSource.Bitmap(drawn);
        _took = clock.Elapsed;
    }

    protected override AutomationPeer OnCreateAutomationPeer() => new Peer(this);

    private sealed partial class Peer(TepDrawnPicture owner) : FrameworkElementAutomationPeer(owner)
    {
        protected override AutomationControlType GetAutomationControlTypeCore() => AutomationControlType.Image;
        protected override string GetClassNameCore() => nameof(Image);
    }
}
