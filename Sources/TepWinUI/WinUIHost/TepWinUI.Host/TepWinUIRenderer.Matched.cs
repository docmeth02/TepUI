using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Media.Animation;
using TepWinUI.Core;
using Windows.Foundation;

namespace TepWinUI.Host;

// .matchedGeometryEffect: a view that comes with the id of one that goes starts where that one is, as large as it.
public sealed partial class TepWinUIRenderer
{
    /// <summary>The views that the batch being applied has made.</summary>
    private readonly HashSet<ulong> _created = new();
    private readonly Dictionary<string, (ulong Handle, Rect Place)> _matchedPlaces = new();

    /// <summary>Before an animated batch changes anything: where the views with an id are.</summary>
    private void NoteMatchedPlaces()
    {
        _created.Clear();
        _matchedPlaces.Clear();
        NoteZoomPlaces();
        if (_store.BatchAnimationName is null) return;
        foreach (var node in _store.Nodes.Values)
        {
            if (node.MatchedGeometryID is not { Length: > 0 } id || node.Collapses is not null) continue;
            if (_elements.TryGetValue(node.Handle, out var view) && PlaceOf(view) is { } place) _matchedPlaces[id] = (node.Handle, place);
        }
    }

    /// <summary>The views that a page can zoom out of, and those pages.</summary>
    private readonly HashSet<ulong> _zooms = new();
    /// <summary>Where the ones on the screen were before the batch.</summary>
    private readonly Dictionary<string, Rect> _zoomSources = new(), _zoomPages = new();

    private void NoteZoom(TepWinUIWidgetNode node)
    {
        if (node.ZoomSourceID is not null || node.ZoomPageID is not null) _zooms.Add(node.Handle);
        else _zooms.Remove(node.Handle);
    }

    private void NoteZoomPlaces()
    {
        _zoomSources.Clear();
        _zoomPages.Clear();
        foreach (var handle in _zooms)
        {
            if (!_store.Nodes.TryGetValue(handle, out var node) || !_elements.TryGetValue(handle, out var view)
                || view is not FrameworkElement { IsLoaded: true } || PlaceOf(view) is not { } place) continue; // a page below has left the window
            if (node.ZoomSourceID is { } source) _zoomSources[source] = place;
            if (node.ZoomPageID is { } page) _zoomPages[page] = place;
        }
    }

    /// <summary>
    /// A new page with <c>.navigationTransition(.zoom)</c> grows out of its source. When it goes, the source comes back from
    /// the page's place. Both also without <c>withAnimation</c>, which only sets the time.
    /// </summary>
    private void ZoomPages()
    {
        if (_zoomSources.Count == 0 && _zoomPages.Count == 0) return;
        var name = _store.BatchAnimationName ?? "easeInOut";
        foreach (var handle in _zooms)
        {
            if (!_store.Nodes.TryGetValue(handle, out var node) || !_elements.TryGetValue(handle, out var view) || view is not FrameworkElement coming) continue;
            Rect start;
            if (node.ZoomPageID is { } page && _created.Contains(handle) && _zoomSources.TryGetValue(page, out var source)) start = source;
            else if (node.ZoomSourceID is { } id && !_zoomSources.ContainsKey(id) && _zoomPages.TryGetValue(id, out var shown)) start = shown;
            else continue;
            if (!new Windows.UI.ViewManagement.UISettings().AnimationsEnabled) return;
            void Move(object? sender, object e)
            {
                if (PlaceOf(coming) is { } own) Pass(coming, start, own, isComing: true, AnimationDuration(name));
                else if (_store.Nodes.ContainsKey(handle)) return;
                coming.LayoutUpdated -= Move;
            }
            coming.LayoutUpdated += Move;
        }
    }

    private static Rect? PlaceOf(UIElement view) =>
        view is FrameworkElement { XamlRoot: not null, ActualWidth: > 0, ActualHeight: > 0 } shown
            ? shown.TransformToVisual(null).TransformBounds(new Rect(0, 0, shown.ActualWidth, shown.ActualHeight)) : null;

    private void MoveMatchedViews(TimeSpan duration)
    {
        if (_matchedPlaces.Count == 0) return;
        foreach (var handle in _created)
        {
            if (!_store.Nodes.TryGetValue(handle, out var node) || node.MatchedGeometryID is not { Length: > 0 } id
                || !_matchedPlaces.TryGetValue(id, out var before) || !_elements.TryGetValue(handle, out var view) || view is not FrameworkElement coming) continue;
            _elements.TryGetValue(before.Handle, out var going);
            void Move(object? sender, object e)
            {
                if (PlaceOf(coming) is not { } after) return;
                coming.LayoutUpdated -= Move;
                Pass(coming, before.Place, after, isComing: true, duration);
                // The other one goes along while its own transition shows it.
                if (going is FrameworkElement old && PlaceOf(old) is { } now) Pass(old, after, now, isComing: false, duration);
            }
            // The first layout with the view in it is before the first frame that shows it.
            coming.LayoutUpdated += Move;
        }
    }

    /// <summary>Moves and stretches a view from another place to its own, or the other way.</summary>
    private static void Pass(FrameworkElement view, Rect other, Rect own, bool isComing, TimeSpan duration)
    {
        // One that is turned or moved by the app stays with that.
        if (view.RenderTransform is not null and not MatrixTransform { Matrix.IsIdentity: true }) return;
        var transform = new CompositeTransform();
        // The story's first values come a frame later: a view that comes would show in its own place until then.
        if (isComing)
        {
            (transform.ScaleX, transform.ScaleY) = (other.Width / own.Width, other.Height / own.Height);
            (transform.TranslateX, transform.TranslateY) = (other.X - own.X, other.Y - own.Y);
        }
        view.RenderTransform = transform;
        var story = new Storyboard();
        void Animate(string property, double there, double here)
        {
            var part = new DoubleAnimation
            {
                From = isComing ? there : here, To = isComing ? here : there, Duration = duration,
                EasingFunction = new CubicEase { EasingMode = EasingMode.EaseInOut },
            };
            Storyboard.SetTarget(part, transform);
            Storyboard.SetTargetProperty(part, property);
            story.Children.Add(part);
        }
        Animate("ScaleX", other.Width / own.Width, 1);
        Animate("ScaleY", other.Height / own.Height, 1);
        Animate("TranslateX", other.X - own.X, 0);
        Animate("TranslateY", other.Y - own.Y, 0);
        story.Completed += (_, _) => { if (ReferenceEquals(view.RenderTransform, transform)) view.ClearValue(UIElement.RenderTransformProperty); };
        story.Begin();
    }
}
