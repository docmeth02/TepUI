using System.Numerics;
using System.Text.Json;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Hosting;
using TepWinUI.Core;

namespace TepWinUI.Host;

// .mask, .clipShape, .blur, .blendMode and the color effects.
public sealed partial class TepWinUIRenderer
{
    private static bool WantsEffects(TepWinUIWidgetNode node) => WantsInnerEffects(node) || WantsOuterEffects(node);

    /// <summary>These are for the content alone, without a background or border around it.</summary>
    private static bool WantsInnerEffects(TepWinUIWidgetNode node) => node.IsMask || node.ClipPathJson is not null;

    /// <summary>These are for all that is drawn of the view.</summary>
    private static bool WantsOuterEffects(TepWinUIWidgetNode node) =>
        node.BlurRadius is >= 0.01 || node.ColorMatrix is { Count: 20 } || node.BlendMode is not null;

    private void SyncEffects(TepWinUIWidgetNode node, Decoration decoration, bool attached)
    {
        if (decoration.InnerEffects is null && WantsInnerEffects(node) && decoration.Content is FrameworkElement content)
        {
            var (across, down) = (content.HorizontalAlignment, content.VerticalAlignment);
            // An element that isn't in a window yet doesn't know its parent.
            var pressable = decoration.Wrapper.Child as TepActionHost;
            if (pressable is null) decoration.Wrapper.Child = null;
            else pressable.Children.Clear();
            var inner = decoration.InnerEffects = new TepEffectHost(content) { HorizontalAlignment = across, VerticalAlignment = down };
            (content.HorizontalAlignment, content.VerticalAlignment) = (HorizontalAlignment.Stretch, VerticalAlignment.Stretch);
            inner.Take();
            if (pressable is null) decoration.Wrapper.Child = inner;
            else pressable.Children.Add(inner);
        }
        SyncInnerEffects(node, decoration);

        if (decoration.OuterEffects is null && WantsOuterEffects(node) && decoration.ShadowHost is { } host)
        {
            decoration.OuterEffects = new TepEffectHost(host) { HorizontalAlignment = host.HorizontalAlignment, VerticalAlignment = host.VerticalAlignment };
            Rewrap(node.Handle, host, decoration.OuterEffects, attached);
            (host.HorizontalAlignment, host.VerticalAlignment) = (HorizontalAlignment.Stretch, VerticalAlignment.Stretch);
            decoration.OuterEffects.Take();
        }
        if (decoration.OuterEffects is not { } outer) return;
        if (node.FillMaxWidth) outer.HorizontalAlignment = HorizontalAlignment.Stretch;
        if (node.FillMaxHeight) outer.VerticalAlignment = VerticalAlignment.Stretch;
        outer.Effects = new()
        {
            Colors = node.ColorMatrix is { Count: 20 } colors ? colors : null, Blur = node.BlurRadius ?? 0, BlendMode = node.BlendMode,
        };
    }

    private static void SyncInnerEffects(TepWinUIWidgetNode node, Decoration decoration)
    {
        if (decoration.InnerEffects is not { } inner) return;
        inner.Effects = new()
        {
            Outline = node.ClipPathJson is { } path ? OutlineOf(path) : null,
            Mask = node.IsMask && decoration.Content is Panel { Children: { Count: > 1 } layers } ? layers[^1] as FrameworkElement : null,
        };
    }

    private static string OutlineOf(string path)
    {
        using var document = JsonDocument.Parse(path);
        return TepCanvasGeometry.TextOf(document.RootElement) ?? "";
    }

    /// <summary>The mask is a child, which may only have come, or be another one, once all of the batch is there.</summary>
    private void SyncMasks()
    {
        foreach (var (handle, decoration) in _decorations)
        {
            if (decoration.InnerEffects is not null && _store.Nodes.TryGetValue(handle, out var node) && node.IsMask) SyncInnerEffects(node, decoration);
        }
    }

    private static readonly System.Runtime.CompilerServices.ConditionalWeakTable<FrameworkElement, object> _clippedToCircles = new();

    /// <summary>.clipShape(Circle()): as wide as the shorter side, in the middle. The corners alone would leave a pill.</summary>
    private static void SyncCircleClip(TepWinUIWidgetNode node, FrameworkElement element)
    {
        var wants = node.ShapeKind == "circle" && node.Kind != "shape";
        if (_clippedToCircles.TryGetValue(element, out _) == wants) return;
        if (wants)
        {
            _clippedToCircles.Add(element, element);
            element.SizeChanged += ClipToCircle;
            if (element.ActualWidth > 0) ClipToCircle(element);
        }
        else
        {
            _clippedToCircles.Remove(element);
            element.SizeChanged -= ClipToCircle;
            ElementCompositionPreview.GetElementVisual(element).Clip = null;
        }
    }

    private static void ClipToCircle(object sender, SizeChangedEventArgs e) => ClipToCircle((FrameworkElement)sender);

    private static void ClipToCircle(FrameworkElement element)
    {
        var size = new Vector2((float)element.ActualWidth, (float)element.ActualHeight);
        var radius = new Vector2(Math.Min(size.X, size.Y) / 2);
        var (from, to) = (size / 2 - radius, size / 2 + radius);
        var visual = ElementCompositionPreview.GetElementVisual(element);
        visual.Clip = visual.Compositor.CreateRectangleClip(from.X, from.Y, to.X, to.Y, radius, radius, radius, radius);
    }
}
