using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Markup;
using Microsoft.UI.Xaml.Media;
using TepWinUI.Core;

namespace TepWinUI.Host;

public sealed partial class TepWinUIRenderer
{
    // Theme brushes (strata-637.18). A brush looked up in code is a fixed color: XamlControlsResources
    // resolves even its Light/Dark theme dictionaries against the app's theme, so a looked-up brush
    // can't follow the window into the other theme. WinUI does re-resolve {ThemeResource} references
    // of elements in the live tree, so each key is read from a hidden probe element whose Background
    // is {ThemeResource key}, and every node is re-applied when the window's theme changes.
    // One host has a part for each theme, for the sheets that have another one than their window.
    private sealed class ThemeProbes(Panel host)
    {
        private readonly Dictionary<ElementTheme, Panel> _parts = new() { [ElementTheme.Default] = host };
        private readonly Dictionary<(ElementTheme, string), Border> _probes = new();

        public ElementTheme Theme => host.ActualTheme;

        public Brush? Of(string key, ElementTheme theme)
        {
            if (!_probes.TryGetValue((theme, key), out var probe))
            {
                if (!_parts.TryGetValue(theme, out var part))
                {
                    _parts[theme] = part = new Grid { RequestedTheme = theme };
                    host.Children.Add(part);
                }
                try
                {
                    probe = ThemedBorder(key);
                }
                catch (Exception)
                {
                    probe = new Border(); // not a resource key: fall through to the app lookup
                }
                part.Children.Add(probe);
                _probes[(theme, key)] = probe;
            }
            return probe.Background;
        }
    }

    /// <summary>Those of the window that is being drawn, and the theme of the sheet, unless it is the window's.</summary>
    private static ThemeProbes? _themeProbes;
    private static ElementTheme _drawnTheme;
    private ThemeProbes? _ownProbes;

    /// <summary>
    /// Gives the renderer a (collapsed) panel in the window's live tree to resolve theme brushes in.
    /// Without one, brushes come from the application resources for the app's theme.
    /// </summary>
    public void AttachThemeProbeHost(Panel host)
    {
        _ownProbes = new ThemeProbes(host);
        UseOwnProbes();
    }

    private void UseOwnProbes() => _themeProbes = _ownProbes ?? _themeProbes;

    internal static ElementTheme ThemeNamed(string? scheme) => scheme switch
    {
        "dark" => ElementTheme.Dark,
        "light" => ElementTheme.Light,
        _ => ElementTheme.Default,
    };

    /// <summary>
    /// The theme of the views in a sheet that has its own, <c>.preferredColorScheme</c>, or in a part of the page
    /// that has, <c>.environment(\.colorScheme)</c>, or in what is inside of these.
    /// </summary>
    private Dictionary<ulong, ElementTheme> _ownThemes = new();

    /// <summary>The parts of pages that WinUI was told a theme for.</summary>
    private readonly HashSet<ulong> _themedParts = new();

    private ElementTheme OwnThemeOf(ulong handle) => _ownThemes.GetValueOrDefault(handle);

    /// <summary>What a sheet asks for, or else the theme of what it is in: another sheet or the window.</summary>
    private ElementTheme ThemeOf(TepWinUIWidgetNode sheet, FrameworkElement host) =>
        ThemeNamed(sheet.PreferredColorScheme) is var own and not ElementTheme.Default ? own
        : OwnThemeOf(sheet.Handle) is var around and not ElementTheme.Default ? around
        : _appliedTheme != ElementTheme.Default ? _appliedTheme : host.ActualTheme;

    /// <summary>Views are made before it is known which sheet they are in, so they get its colors here.</summary>
    private void SyncOwnThemes()
    {
        _themedParts.RemoveWhere(handle => !_store.Nodes.ContainsKey(handle));
        if (_ownThemes.Count == 0 && _store.Nodes.Values.All(n => n.PreferredColorScheme is null)) return;
        var before = _ownThemes;
        _ownThemes = new();
        if (_store.RootHandle is ulong root) Visit(root, ElementTheme.Default);
        foreach (var handle in _ownThemes.Keys.Union(before.Keys))
        {
            if (OwnThemeOf(handle) != before.GetValueOrDefault(handle) && _store.Nodes.TryGetValue(handle, out var node)) Recolor(node);
        }

        void Visit(ulong handle, ElementTheme theme)
        {
            if (theme != ElementTheme.Default) _ownThemes[handle] = theme;
            if (!_store.Nodes.TryGetValue(handle, out var node)) return;
            var asked = ThemeNamed(node.PreferredColorScheme);
            var inside = asked != ElementTheme.Default ? asked : theme;
            // The first child of a sheet is the view that it is attached to.
            var isSheet = PresentationKinds.Contains(node.Kind);
            if (!isSheet) SyncPart(handle, asked);
            if (!isSheet && inside != ElementTheme.Default) _ownThemes[handle] = inside;
            for (var i = 0; i < node.SafeChildren.Count; i++) Visit(node.SafeChildren[i], i == 0 && isSheet ? theme : inside);
        }

        // Texts and controls take their colors from WinUI's own theme.
        void SyncPart(ulong handle, ElementTheme asked)
        {
            if (asked != ElementTheme.Default) _themedParts.Add(handle);
            else if (!_themedParts.Remove(handle)) return;
            if (_elements.TryGetValue(handle, out var element) && element is FrameworkElement part && part.RequestedTheme != asked) part.RequestedTheme = asked;
        }
    }

    /// <summary>The brushes that are looked up until the end of the scope are in the theme of this view.</summary>
    private DrawnTheme DrawFor(ulong handle)
    {
        var drawn = new DrawnTheme(_drawnTheme);
        _drawnTheme = OwnThemeOf(handle);
        return drawn;
    }

    private readonly struct DrawnTheme(ElementTheme before) : IDisposable
    {
        public void Dispose() => _drawnTheme = before;
    }

    private ElementTheme _appliedTheme = ElementTheme.Default;

    /// <summary>
    /// Called by the window when its content's actual theme changes (system switch or an explicit
    /// RequestedTheme): re-resolves every theme brush the host has applied.
    /// </summary>
    public void ApplyTheme(ElementTheme theme)
    {
        if (theme == _appliedTheme) return;
        var first = _appliedTheme == ElementTheme.Default;
        _appliedTheme = theme;
        // Before that, the brushes were the app's. That is right for all but what has a theme of its own.
        var ofApp = Application.Current.RequestedTheme == ApplicationTheme.Dark ? ElementTheme.Dark : ElementTheme.Light;
        if (first && theme == ofApp && _ownThemes.Count == 0) return;
        // Let the theme change reach the probes before reading them back.
        Microsoft.UI.Dispatching.DispatcherQueue.GetForCurrentThread()?.TryEnqueue(Microsoft.UI.Dispatching.DispatcherQueuePriority.Low, ReapplyThemeBrushes);
    }

    private void ReapplyThemeBrushes()
    {
        UseOwnProbes();
        foreach (var node in _store.Nodes.Values.ToList()) Recolor(node);
        OnBatchApplied();
    }

    private void Recolor(TepWinUIWidgetNode node)
    {
        OnNodeUpdated(node);
        // Dividers take their stroke when created; an explicit .background still wins.
        if (node.Kind == "divider" && node.BackgroundHex is null &&
            _elements.TryGetValue(node.Handle, out var el) && ContentElementOf(node.Handle, el) is Border line)
        {
            line.Background = DividerBrush(OwnThemeOf(node.Handle));
        }
    }

    /// <summary>Whether the views being drawn are in Dark Mode, as their window or, before it has content, the app is.</summary>
    private static bool IsDarkTheme =>
        _drawnTheme != ElementTheme.Default ? _drawnTheme == ElementTheme.Dark
        : _themeProbes is { } probes ? probes.Theme == ElementTheme.Dark
        : Application.Current.RequestedTheme == ApplicationTheme.Dark;

    /// <summary>A Fluent theme brush for a theme, or for that of the views being drawn.</summary>
    internal static Brush? ThemeBrush(string key, ElementTheme theme = ElementTheme.Default)
    {
        if (_themeProbes?.Of(key, theme == ElementTheme.Default ? _drawnTheme : theme) is { } themed) return themed;
        return Application.Current.Resources.TryGetValue(key, out var value) ? value as Brush : null;
    }

    /// <summary>A border whose brushes WinUI keeps in the theme of where it is.</summary>
    internal static Border ThemedBorder(string background, string? border = null) =>
        (Border)XamlReader.Load(
            "<Border xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation' " +
            $"Background='{{ThemeResource {background}}}'" + (border is null ? "" : $" BorderBrush='{{ThemeResource {border}}}'") + "/>");

    private static Brush DividerBrush(ElementTheme theme = ElementTheme.Default) =>
        ThemeBrush("DividerStrokeColorDefaultBrush", theme) ?? new SolidColorBrush(Microsoft.UI.Colors.Gray);
}
