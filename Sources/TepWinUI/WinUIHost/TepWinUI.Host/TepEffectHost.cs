using System.Numerics;
using Microsoft.UI.Composition;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Hosting;
using Microsoft.UI.Xaml.Media;
using Windows.Graphics.Effects;

namespace TepWinUI.Host;

/// <summary>What is made of the picture of a view, in this order.</summary>
internal sealed record TepViewEffects
{
    /// <summary>Of a path, in the language of Path.Data. The view shows inside it.</summary>
    public string? Outline { get; init; }
    /// <summary>The view shows where and as much as this one, which is somewhere inside it, is opaque.</summary>
    public FrameworkElement? Mask { get; init; }
    /// <summary>Four rows of five, see <see cref="D2DEffect.Matrix"/>.</summary>
    public IReadOnlyList<double>? Colors { get; init; }
    public double Blur { get; init; }
    /// <summary>How it is mixed with all that is behind it in the window.</summary>
    public string? BlendMode { get; init; }

    public bool IsNone => Outline is null && Mask is null && Colors is null && Blur < 0.01 && BlendMode is null;

    /// <summary>One brush does for both: at most the radius differs.</summary>
    public bool IsLike(TepViewEffects other) =>
        Outline == other.Outline && Mask == other.Mask && BlendMode == other.BlendMode && Blur < 0.01 == other.Blur < 0.01 &&
        (Colors ?? []).SequenceEqual(other.Colors ?? []);
}

/// <summary>
/// Shows what effects make of a view. The view itself is in here too, laid out as ever and not seen, for clicks, the
/// focus and what is read aloud. The compositor draws a live picture of it, which doesn't contain the opacity of its root.
/// </summary>
internal sealed class TepEffectHost : Grid
{
    private const string Radius = "blur.BlurAmount";
    private readonly FrameworkElement _view;
    private readonly Canvas _shown = new() { IsHitTestVisible = false };
    private Canvas? _outline;
    private TepViewEffects _effects = new();
    private CompositionEffectBrush? _brush;
    private SpriteVisual? _sprite;
    private readonly List<(CompositionVisualSurface Surface, FrameworkElement Of)> _pictures = [];

    public TepEffectHost(FrameworkElement view)
    {
        _view = view;
        Children.Add(_shown);
        SizeChanged += (_, _) => Fit();
    }

    /// <summary>Takes the view in, once it has left its former place.</summary>
    public void Take() => Children.Insert(0, _view);

    public TepViewEffects Effects
    {
        get => _effects;
        set
        {
            var isLike = _effects.IsLike(value);
            if (_effects.Mask is { } old && old != value.Mask)
            {
                old.SizeChanged -= FitMask;
                Hide(old, false);
            }
            if (value.Mask is { } mask && mask != _effects.Mask)
            {
                mask.SizeChanged += FitMask;
                Hide(mask, true);
            }
            _effects = value;
            if (!isLike) Build();
            if (_brush is not null && value.Blur >= 0.01) _brush.Properties.InsertScalar(Radius, (float)Math.Min(value.Blur, 250));
            Fit();
        }
    }

    private static void Hide(UIElement element, bool isHidden) => ElementCompositionPreview.GetElementVisual(element).Opacity = isHidden ? 0 : 1;

    private void FitMask(object sender, SizeChangedEventArgs e) => Fit();

    private void Build()
    {
        _pictures.Clear();
        if (_outline is not null) Children.Remove(_outline);
        (_outline, _brush, _sprite) = (null, null, null);
        Hide(_view, !_effects.IsNone);
        if (_effects.IsNone)
        {
            ElementCompositionPreview.SetElementChildVisual(_shown, null);
            return;
        }

        var compositor = ElementCompositionPreview.GetElementVisual(this).Compositor;
        var sources = new List<CompositionBrush>();
        IGraphicsEffectSource Use(CompositionBrush brush)
        {
            sources.Add(brush);
            return new CompositionEffectSourceParameter($"use{sources.Count - 1}");
        }
        IGraphicsEffectSource Picture(FrameworkElement of)
        {
            var surface = compositor.CreateVisualSurface();
            surface.SourceVisual = ElementCompositionPreview.GetElementVisual(of);
            _pictures.Add((surface, of));
            return Use(compositor.CreateSurfaceBrush(surface));
        }

        var made = Picture(_view);
        if (_effects.Outline is { } path)
        {
            _outline = new Canvas { IsHitTestVisible = false };
            _outline.Children.Add(new Microsoft.UI.Xaml.Shapes.Path { Data = TepCanvasGeometry.Make(path), Fill = new SolidColorBrush(Microsoft.UI.Colors.Black) });
            Hide(_outline, true);
            Children.Add(_outline);
            made = D2DEffect.Composite(3, made, Picture(_outline));
        }
        if (_effects.Mask is { } mask) made = D2DEffect.Composite(3, made, Picture(mask));
        if (_effects.Colors is { } colors) made = D2DEffect.Matrix(colors, made);
        string[] moving = [];
        if (_effects.Blur >= 0.01)
        {
            made = new D2DEffect(D2DEffect.BlurId, [(float)Math.Min(_effects.Blur, 250), 1u, 0u], made) { Name = "blur", FirstProperty = "BlurAmount" };
            moving = [Radius];
        }
        if (_effects.BlendMode is { } mode) made = new TepCanvasLayer(1, mode, [], 0).On(Use(compositor.CreateBackdropBrush()), made);

        // The compositor takes no brush that is a source by itself, so there is always an effect.
        _brush = compositor.CreateEffectFactory((IGraphicsEffect)made, moving).CreateBrush();
        for (var use = 0; use < sources.Count; use++) _brush.SetSourceParameter($"use{use}", sources[use]);
        _sprite = compositor.CreateSpriteVisual();
        _sprite.Brush = _brush;
        ElementCompositionPreview.SetElementChildVisual(_shown, _sprite);
    }

    private void Fit()
    {
        if (_sprite is null) return;
        // What is drawn beside the view, and what the blur spreads.
        var around = new Vector2((float)(_effects.Outline is null && _effects.Mask is null ? Beside + 3 * _effects.Blur : 0));
        var size = new Vector2((float)ActualWidth, (float)ActualHeight) + 2 * around;
        _sprite.Offset = new Vector3(-around, 0);
        _sprite.Size = size;
        foreach (var (surface, of) in _pictures)
        {
            var place = of == _effects.Mask && XamlRoot is not null ? of.TransformToVisual(this).TransformPoint(default) : default;
            surface.SourceOffset = -around - new Vector2((float)place.X, (float)place.Y);
            surface.SourceSize = size;
        }
    }

    /// <summary>For a shadow, or a view in it that is moved beyond its edge.</summary>
    private const double Beside = 24;
}
