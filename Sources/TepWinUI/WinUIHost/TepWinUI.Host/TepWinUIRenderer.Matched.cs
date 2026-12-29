using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Media.Animation;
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
        if (_store.BatchAnimationName is null) return;
        foreach (var node in _store.Nodes.Values)
        {
            if (node.MatchedGeometryID is not { Length: > 0 } id || node.Collapses is not null) continue;
            if (_elements.TryGetValue(node.Handle, out var view) && PlaceOf(view) is { } place) _matchedPlaces[id] = (node.Handle, place);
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
