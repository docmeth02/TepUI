using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using TepWinUI.Core;

namespace TepWinUI.Host;

/// <summary>
/// What the app does with the controls of views with <c>.nativeControl("name")</c>, for what SwiftUI has no word
/// for. Register it once, before the first window opens (in <c>OnTepLaunched</c>).
/// </summary>
/// <example><code>
/// TepWinUINativeControls.Register("spell-checked", control =>
/// {
///     if (control is TextBox box) box.IsSpellCheckEnabled = true;
/// });
/// </code></example>
public static class TepWinUINativeControls
{
    private static readonly Dictionary<string, Action<FrameworkElement>> Adjusters = new();

    /// <summary>
    /// <paramref name="adjust"/> gets the control on the UI thread, each time that TepUI has set it up. Which
    /// control a view has can change with a version of TepUI, so check its type. Don't keep it: it goes with its
    /// view. As it runs often, add no event handlers in it without taking the last ones off.
    /// </summary>
    public static void Register(string name, Action<FrameworkElement> adjust) => Adjusters[name] = adjust;

    internal static Action<FrameworkElement>? For(string name) => Adjusters.GetValueOrDefault(name);
}

public sealed partial class TepWinUIRenderer
{
    // The views whose control the app has asked for.
    private readonly HashSet<ulong> _handedControls = new();

    private void NoteNativeControl(TepWinUIWidgetNode node)
    {
        if (node.ControlName is null) _handedControls.Remove(node.Handle);
        else _handedControls.Add(node.Handle);
    }

    /// <summary>Last in a batch, so that what the app sets stays.</summary>
    private void AdjustNativeControls()
    {
        if (_handedControls.Count == 0) return;
        var restyled = InChangedLists();
        foreach (var handle in _handedControls.ToList())
        {
            if (!_changed.Has(handle) && !restyled.Contains(handle)) continue;
            if (!_store.Nodes.TryGetValue(handle, out var node) || node.ControlName is not { } name ||
                TepWinUINativeControls.For(name) is not { } adjust ||
                !TryGetContentElement(handle, out var element) || element is not FrameworkElement control) continue;
            if (control is Grid { Children: [TextBlock, ToggleSwitch toggle, ..] } && node.Kind == "toggle") control = toggle; // not the row with its label
            var wasApplying = _isApplyingProperties;
            _isApplyingProperties = true; // what the app changes is no choice of the person
            try { adjust(control); }
            finally { _isApplyingProperties = wasApplying; }
        }
    }

    /// <summary>A list with a change in it styles all its rows again.</summary>
    private HashSet<ulong> InChangedLists()
    {
        var found = new HashSet<ulong>();
        var next = new Stack<ulong>(_store.Nodes.Values
            .Where(n => n.Kind is "list" or "form" && _changed.Within(n.Handle, _store.Nodes)).Select(n => n.Handle));
        while (next.TryPop(out var handle))
        {
            if (!found.Add(handle) || !_store.Nodes.TryGetValue(handle, out var node)) continue;
            foreach (var child in node.SafeChildren) next.Push(child);
        }
        return found;
    }
}
