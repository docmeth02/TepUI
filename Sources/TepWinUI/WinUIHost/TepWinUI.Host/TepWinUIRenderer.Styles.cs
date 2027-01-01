using System.Buffers;
using System.Runtime.InteropServices.WindowsRuntime;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Media.Imaging;
using TepWinUI.Core;

namespace TepWinUI.Host;

// .pickerStyle, .textFieldStyle, .listStyle, .tint, .badge and Image sources/content modes
// (strata-637.7). Cases in docs/conformance/styles.md.
public sealed partial class TepWinUIRenderer
{
    // ---- Picker styles ----------------------------------------------------------------------

    /// <summary>.pickerStyle(.segmented): a SelectorBar, one item per option, "More" for the rest.</summary>
    private TepSelectorBar CreateSegmentedPicker(ulong handle)
    {
        var bar = new TepSelectorBar();
        bar.Chosen += index =>
        {
            if (!_isApplyingProperties) _events.SendSelectionChanged(handle, index);
        };
        return bar;
    }

    private static void ApplySegmentedPicker(TepSelectorBar bar, TepWinUIWidgetNode node)
    {
        var options = node.Options ?? Array.Empty<string>();
        // Empty for an option with a text.
        var pictures = options.Select((_, i) => (node.TabFluentIcons?.ElementAtOrDefault(i) ?? "", node.TabGlyphs?.ElementAtOrDefault(i) ?? "")).ToList();
        bar.Apply(options, pictures, node.SelectedIndex, node.Title ?? string.Empty);
    }

    /// <summary>.pickerStyle(.inline): the options laid out as radio buttons under the label.</summary>
    private RadioButtons CreateInlinePicker(ulong handle)
    {
        var radios = new RadioButtons();
        radios.SelectionChanged += (_, _) =>
        {
            if (!_isApplyingProperties && radios.SelectedIndex >= 0 && radios.IsLoaded) _events.SendSelectionChanged(handle, radios.SelectedIndex);
        };
        // RadioButtons drops a selection made before its items are realized; restore it on load.
        radios.Loaded += (_, _) =>
        {
            if (radios.Tag is int wanted && radios.SelectedIndex != wanted)
            {
                _isApplyingProperties = true;
                try { radios.SelectedIndex = wanted; } finally { _isApplyingProperties = false; }
            }
        };
        return radios;
    }

    private static void ApplyInlinePicker(RadioButtons radios, TepWinUIWidgetNode node)
    {
        radios.Header = VisibleLabel(node);
        NameHiddenLabel(radios, node);
        var options = node.Options ?? Array.Empty<string>();
        if (radios.ItemsSource is not IReadOnlyList<string> current || !current.SequenceEqual(options))
        {
            radios.ItemsSource = options.ToList();
        }
        // .horizontalRadioGroupLayout: fewer beside each other where there isn't the room.
        radios.MaxColumns = node.HasRadiosInRow ? Math.Max(1, options.Count) : 1;
        var selected = node.SelectedIndex < options.Count ? node.SelectedIndex : -1;
        radios.Tag = selected;
        radios.SelectedIndex = selected;
    }

    // ---- TextField styles -------------------------------------------------------------------

    private static readonly string[] PlainTextBoxKeys =
    {
        "TextControlBackground", "TextControlBackgroundPointerOver", "TextControlBackgroundFocused", "TextControlBackgroundDisabled",
        "TextControlBorderBrush", "TextControlBorderBrushPointerOver", "TextControlBorderBrushFocused", "TextControlBorderBrushDisabled",
    };

    /// <summary>
    /// .textFieldStyle(.plain): no box, no border, no focus underline (lightweight styling
    /// resources, set before the template applies). .roundedBorder / automatic: the Fluent box.
    /// </summary>
    private static void ApplyTextFieldStyle(Control box, string? style, string? background, bool isField = false, bool hidesBackground = false)
    {
        var plain = style == "plain" || hidesBackground; // .scrollContentBackground(.hidden)
        foreach (var key in PlainTextBoxKeys)
        {
            // The app's own background stays under the pointer, and with the keyboard in it.
            if (plain) box.Resources[key] = (key.Contains("Background") ? BrushFrom(background) : null) ?? new SolidColorBrush(Microsoft.UI.Colors.Transparent);
            else box.Resources.Remove(key);
        }
        if (plain)
        {
            box.BorderThickness = new Thickness(0);
            box.Padding = new Thickness(0, 4, 0, 4);
        }
        else
        {
            box.ClearValue(Control.BorderThicknessProperty);
            // Fluent's own (10, 5, 6, 6) makes a box of text 33 high, beside buttons of 32.
            if (!isField) box.ClearValue(Control.PaddingProperty);
            else box.Padding = new Thickness(10, 5, 6, 5);
        }
    }

    // ---- Button styles ----------------------------------------------------------------------

    /// Sent for .buttonStyle(.plain) / .borderless (WinUI3StyleRenderer.plainButtonStyleKey).
    private const string PlainButtonStyleKey = "TepPlainButtonStyle";

    private static readonly string[] PlainButtonKeys =
    {
        "ButtonBackground", "ButtonBackgroundPointerOver", "ButtonBackgroundPressed", "ButtonBackgroundDisabled",
        "ButtonBorderBrush", "ButtonBorderBrushPointerOver", "ButtonBorderBrushPressed", "ButtonBorderBrushDisabled",
    };

    /// <summary><c>.buttonBorderShape</c>: the corners of a button that has a background.</summary>
    private static double? ButtonCorner(TepWinUIWidgetNode node)
    {
        if (node.ButtonBorderShape is not { } shape || node.FluentButtonStyle == PlainButtonStyleKey) return null;
        if (shape is "capsule" or "circle") return double.PositiveInfinity;
        // "roundedRectangle(12.0)", or without a radius Fluent's own.
        return shape.IndexOf('(') is > 0 and var at &&
            double.TryParse(shape[(at + 1)..].TrimEnd(')'), System.Globalization.CultureInfo.InvariantCulture, out var radius) ? radius : null;
    }

    private static bool IsCircle(TepWinUIWidgetNode node) => node.ButtonBorderShape == "circle" && node.FluentButtonStyle != PlainButtonStyleKey;

    /// The room around a button's label for `.controlSize`; null leaves Fluent's own (11, 5, 11, 6).
    private static Thickness? ButtonPadding(string? controlSize) => controlSize switch
    {
        "mini" => new Thickness(6, 0, 6, 1),
        "small" => new Thickness(8, 2, 8, 3),
        "large" => new Thickness(18, 9, 18, 10),
        "extraLarge" => new Thickness(24, 13, 24, 14),
        _ => null,
    };

    /// <summary>
    /// The height a bordered button of its <c>.controlSize</c> has at least. A button with only an icon or
    /// smaller text would be a little lower, and sit unevenly beside a text box or another button.
    /// Null for a plain button, and for one whose frame asks for less. ViewThatFits counts on these heights (_buttonSize in Swift).
    /// </summary>
    private static double? StandardButtonHeight(TepWinUIWidgetNode node, FrameworkElement element)
    {
        if (element is not (Button or DropDownButton) || node.FluentButtonStyle == PlainButtonStyleKey) return null;
        double height = node.ControlSize switch { "mini" => 24, "small" => 28, _ => 32 };
        return node.Height < height || node.MaxHeight < height ? null : height;
    }

    /// <summary>
    /// .buttonStyle(.plain) / .borderless: just the label, no Fluent background or border
    /// (lightweight styling resources, set before the template applies), and no padding so the
    /// label's own frame sets the size. Other styles keep the Fluent button.
    /// </summary>
    private static void ApplyPlainButtonStyle(Button button, bool plain)
    {
        foreach (var key in PlainButtonKeys)
        {
            if (plain) button.Resources[key] = new SolidColorBrush(Microsoft.UI.Colors.Transparent);
            else button.Resources.Remove(key);
        }
        if (plain)
        {
            button.BorderThickness = new Thickness(0);
            button.Padding = new Thickness(0);
            button.MinWidth = 0;
        }
        else
        {
            button.ClearValue(Control.BorderThicknessProperty);
            button.ClearValue(Control.PaddingProperty);
            button.ClearValue(FrameworkElement.MinWidthProperty);
        }
    }

    /// <summary>
    /// The brushes made for a menu's button, whose colors can change. Its resources don't tell which those are: for a key
    /// that the button doesn't have they give the brush of the system's theme, which can't be changed.
    /// </summary>
    private readonly System.Runtime.CompilerServices.ConditionalWeakTable<DropDownButton, Dictionary<string, SolidColorBrush>> _menuBrushes = new();

    /// <summary>
    /// A Menu's button style. AccentButtonStyle has a push button's template, without the arrow, so a
    /// prominent one keeps its own and takes the accent colors, in each of its states.
    /// </summary>
    /// <summary>
    /// Changes only what differs between the first and the last that stay. In an open list WinUI then highlights the
    /// selected one, so the one that was highlighted gets that back, if it is still there.
    /// </summary>
    private static void SetChoices(ComboBox combo, IReadOnlyList<string> choices)
    {
        var items = combo.Items;
        if (items.Count == choices.Count && items.SequenceEqual(choices)) return;
        ComboBoxItem? Row(int index) => combo.ContainerFromIndex(index) as ComboBoxItem;
        var highlighted = combo.IsDropDownOpen ? Enumerable.Range(0, items.Count).Select(Row).FirstOrDefault(row => row is not null && row.FocusState != FocusState.Unfocused) : null;
        var (state, text) = (highlighted?.FocusState ?? FocusState.Unfocused, highlighted?.Content as string);
        var (start, end, newEnd) = (0, items.Count, choices.Count);
        while (start < end && start < newEnd && items[start] as string == choices[start]) start++;
        while (end > start && newEnd > start && items[end - 1] as string == choices[newEnd - 1]) (end, newEnd) = (end - 1, newEnd - 1);
        while (end > start) items.RemoveAt(--end);
        for (var i = start; i < newEnd; i++) items.Insert(i, choices[i]);
        if (text is null || items.IndexOf(text) is not (>= 0 and var index)) return;
        combo.UpdateLayout();
        Row(index)?.Focus(state);
    }

    /// <summary>What a row is dragged by has to be large enough to take hold of.</summary>
    private static readonly Thickness RowHandlePadding = new(8, 7, 8, 7);

    private bool IsRowHandle(ulong handle) => _store.Nodes.GetValueOrDefault(handle) is { Kind: "group", GestureKind: "rowHandle" };

    private void ApplyMenuButtonStyle(DropDownButton button, TepWinUIWidgetNode node)
    {
        var plain = node.FluentButtonStyle == PlainButtonStyleKey;
        var prominent = node.FluentButtonStyle == "AccentButtonStyle";
        Brush? Normal(string part, bool isFilled) =>
            prominent ? ThemeBrush("AccentButton" + part) : plain && isFilled ? new SolidColorBrush(Microsoft.UI.Colors.Transparent) : null;
        SetOptional(button, Control.BackgroundProperty, Normal("Background", true));
        SetOptional(button, Control.BorderBrushProperty, Normal("BorderBrush", true));
        // Only its label, like a plain button. The room of the edges would take that of its neighbors.
        SetOptional(button, Control.PaddingProperty, plain ? IsRowHandle(_parentOf.GetValueOrDefault(node.Handle)) ? RowHandlePadding : new Thickness(0) : null);
        SetOptional(button, Control.BorderThicknessProperty, plain ? new Thickness(0) : null);
        SetOptional(button, FrameworkElement.MinWidthProperty, plain ? 0.0 : null);
        if (node.ForegroundHex is null) SetOptional(button, Control.ForegroundProperty, Normal("Foreground", false));
        foreach (var state in new[] { "", "PointerOver", "Pressed", "Disabled" })
        {
            foreach (var part in new[] { "Background", "BorderBrush", "Foreground" }) Set("Button" + part + state, "AccentButton" + part + state);
            Set("DropDownButtonForegroundSecondary" + state, "AccentButtonForeground" + state); // the arrow
        }

        void Set(string key, string accent)
        {
            var owned = _menuBrushes.GetOrCreateValue(button);
            if (prominent && ThemeBrush(accent) is SolidColorBrush solid)
            {
                if (!owned.TryGetValue(key, out var own)) button.Resources[key] = owned[key] = own = new SolidColorBrush();
                (own.Color, own.Opacity) = (solid.Color, solid.Opacity);
                return;
            }
            owned.Remove(key);
            if (prominent && ThemeBrush(accent) is { } brush) button.Resources[key] = brush;
            else button.Resources.Remove(key);
        }
    }

    // ---- List styles ------------------------------------------------------------------------

    /// <summary>
    /// .listStyle: inset / insetGrouped / grouped draw the rows on a rounded card inset from
    /// the edges; sidebar uses compact rows on the pane background; plain / automatic are flush.
    /// </summary>
    private void ApplyListStyle(TepWinUIWidgetNode node, Panel list)
    {
        if (list is not StackPanel stack) return;
        switch (node.ListStyle)
        {
            case "inset":
            case "insetGrouped":
            case "grouped":
                stack.Background = ThemeBrush("CardBackgroundFillColorDefaultBrush");
                stack.BorderBrush = ThemeBrush("CardStrokeColorDefaultBrush");
                stack.BorderThickness = new Thickness(1);
                stack.CornerRadius = new CornerRadius(8);
                stack.Padding = new Thickness(4);
                stack.Margin = node.ListStyle == "grouped" ? new Thickness(0) : new Thickness(12, 4, 12, 4);
                break;
            case "sidebar":
                stack.Background = null;
                stack.BorderThickness = new Thickness(0);
                stack.CornerRadius = new CornerRadius(0);
                stack.Padding = new Thickness(4, 0, 4, 0);
                stack.Spacing = 2;
                break;
            default:
                if (node.BackgroundHex is null) stack.ClearValue(Panel.BackgroundProperty);
                stack.ClearValue(StackPanel.BorderThicknessProperty);
                stack.ClearValue(StackPanel.CornerRadiusProperty);
                if (node.Padding is null) stack.ClearValue(StackPanel.PaddingProperty);
                if (node.ListStyle == "plain") stack.Spacing = 0; // its rows have the room
                break;
        }
    }

    // ---- Tint -------------------------------------------------------------------------------

    // Lightweight-styling keys that carry the accent color in the Fluent control templates;
    // set on a view, they apply to the controls inside it (resource lookup walks up the tree).
    private static readonly string[] TintKeys =
    {
        "AccentButtonBackground", "AccentButtonBackgroundPointerOver", "AccentButtonBackgroundPressed",
        "ToggleSwitchFillOn", "ToggleSwitchFillOnPointerOver", "ToggleSwitchFillOnPressed",
        "ToggleSwitchStrokeOn", "ToggleSwitchStrokeOnPointerOver", "ToggleSwitchStrokeOnPressed",
        "SliderTrackValueFill", "SliderTrackValueFillPointerOver", "SliderTrackValueFillPressed",
        "SliderThumbBackground", "SliderThumbBackgroundPointerOver", "SliderThumbBackgroundPressed",
        "CheckBoxCheckBackgroundFillChecked", "CheckBoxCheckBackgroundFillCheckedPointerOver", "CheckBoxCheckBackgroundFillCheckedPressed",
        "CheckBoxCheckBackgroundStrokeChecked", "CheckBoxCheckBackgroundStrokeCheckedPointerOver", "CheckBoxCheckBackgroundStrokeCheckedPressed",
        "RadioButtonOuterEllipseCheckedFill", "RadioButtonOuterEllipseCheckedFillPointerOver", "RadioButtonOuterEllipseCheckedFillPressed",
        "RadioButtonOuterEllipseCheckedStroke", "RadioButtonOuterEllipseCheckedStrokePointerOver", "RadioButtonOuterEllipseCheckedStrokePressed",
        "HyperlinkButtonForeground", "HyperlinkButtonForegroundPointerOver", "HyperlinkButtonForegroundPressed",
        "SelectorBarSelectedPillBackground", "SelectorBarItemPillFill",
        "ProgressBarForeground", "ProgressRingForegroundThemeBrush",
    };

    /// <summary>Each with a brush of its own, whose color can change: a control does not notice another brush in its resources.</summary>
    private readonly Dictionary<FrameworkElement, Brush> _tinted = new();

    /// <summary>.tint(_:): the accent color of the controls in this view.</summary>
    private void ApplyTint(FrameworkElement element, string? tintHex)
    {
        if (BrushFrom(tintHex) is not { } brush)
        {
            if (_tinted.Remove(element))
            {
                foreach (var key in TintKeys) element.Resources.Remove(key);
                if (element is ProgressBar or ProgressRing) ((Control)element).ClearValue(Control.ForegroundProperty);
            }
            return;
        }
        if (brush is SolidColorBrush solid)
        {
            if (_tinted.GetValueOrDefault(element) is SolidColorBrush own)
            {
                (own.Color, own.Opacity) = (solid.Color, solid.Opacity);
                return;
            }
            brush = new SolidColorBrush(solid.Color) { Opacity = solid.Opacity };
        }
        _tinted[element] = brush;
        foreach (var key in TintKeys) element.Resources[key] = brush;
        if (element is ProgressBar or ProgressRing) ((Control)element).Foreground = brush;
    }

    // ---- Images -----------------------------------------------------------------------------

    private static readonly string[] ImageExtensions = { "", ".png", ".jpg", ".jpeg", ".gif", ".bmp", ".svg" };

    /// <summary>
    /// Image(_ name:) loads Assets/&lt;name&gt;(.png|.jpg|…) next to the app; Image(filePath:) and URL
    /// images load from their location. Not resizable: natural size; .resizable(): fills its frame;
    /// with .aspectRatio(contentMode: .fit/.fill): Uniform / UniformToFill (cropped to the frame).
    /// </summary>
    private static void ApplyImageSource(Microsoft.UI.Xaml.Controls.Image img, TepWinUIWidgetNode node)
    {
        img.Stretch = !node.ImageResizable ? Stretch.None : PictureModeOf(node) switch
        {
            "fit" => Stretch.Uniform,
            "fill" => Stretch.UniformToFill,
            _ => Stretch.Fill,
        };
        if (node.IsTemplateImage)
        {
            TepTemplateImage.Show(img, PictureSourceOf(node), BrushFrom(node.ForegroundHex));
            return;
        }
        TepTemplateImage.Stop(img);
        if (!string.IsNullOrEmpty(node.ImageDataBase64)) return; // decoded by the caller
        var location = ResolveImageLocation(node);
        if (location is null || string.Equals(img.Tag as string, location, StringComparison.Ordinal)) return;
        if (Uri.TryCreate(location, UriKind.Absolute, out var uri))
        {
            img.Source = ImageSourceFor(uri);
            img.Tag = location;
        }
    }

    /// <summary>
    /// "fit", "fill" or null. An image has a mode of its own, but .scaledToFit() and .scaledToFill() are any view's. With a
    /// ratio of the app's (see <see cref="WantsRatioBox"/>) the image is stretched to that.
    /// </summary>
    private static string? PictureModeOf(TepWinUIWidgetNode node) =>
        WantsRatioBox(node) ? null : node.ImageContentMode ?? node.AspectRatioContentMode;

    private static TepPictureSource PictureSourceOf(TepWinUIWidgetNode node) =>
        string.IsNullOrEmpty(node.ImageDataBase64) ? new(ResolveImageLocation(node), null) : new(null, node.ImageDataBase64);

    /// <summary>Whether WinUI's image can't show it. An SVG file has no pixels to draw with, so that is stretched.</summary>
    private static bool IsDrawnPicture(TepWinUIWidgetNode node) =>
        node.ImageResizable && (node.ImageResizing is not null || node.ImageIsSharp) && !PictureSourceOf(node).IsSvg;

    /// <summary>An animation shows many images of one size after the other, which all go into the same bitmap.</summary>
    private void ShowPixels(Microsoft.UI.Xaml.Controls.Image img, ulong handle, TepImagePixels pixels)
    {
        if (img.Tag is TepImagePixels shown && shown == pixels) return;
        if ((long)pixels.Width * pixels.Height * 4 > Array.MaxLength) return;
        var count = pixels.Width * pixels.Height * 4;
        var buffer = ArrayPool<byte>.Shared.Rent(count);
        try
        {
            if (!_events.CopyPixels(handle, pixels.Number, buffer, count)) return;
            var bitmap = img.Tag is TepImagePixels old && (old.Width, old.Height) == (pixels.Width, pixels.Height)
                ? img.Source as WriteableBitmap : null;
            bitmap ??= new WriteableBitmap(pixels.Width, pixels.Height);
            buffer.CopyTo(0, bitmap.PixelBuffer, 0, count);
            bitmap.Invalidate();
            if (!ReferenceEquals(img.Source, bitmap)) img.Source = bitmap;
            img.Tag = pixels;
        }
        finally
        {
            ArrayPool<byte>.Shared.Return(buffer);
        }
    }

    private static ImageSource ImageSourceFor(Uri uri)
    {
        ImageSource source = uri.AbsoluteUri.EndsWith(".svg", StringComparison.OrdinalIgnoreCase) ? SvgSource(uri) : new BitmapImage(uri);
        TepViewPictures.Expect(source);
        return source;
    }

    /// <summary>An SVG file, its style sheet written onto its shapes (see <see cref="SvgStyles"/>).</summary>
    private static SvgImageSource SvgSource(Uri uri)
    {
        string? inlined = null;
        try
        {
            if (uri.IsFile) inlined = SvgStyles.Inline(File.ReadAllText(uri.LocalPath));
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            // Left to SvgImageSource, which reports the file it can't open.
        }
        if (inlined is null) return new SvgImageSource(uri);
        var source = new SvgImageSource();
        _ = source.SetSourceAsync(new MemoryStream(System.Text.Encoding.UTF8.GetBytes(inlined)).AsRandomAccessStream());
        return source;
    }

    private static string? ResolveImageLocation(TepWinUIWidgetNode node)
    {
        if (!string.IsNullOrEmpty(node.UrlString))
        {
            var url = node.UrlString!;
            if (Uri.TryCreate(url, UriKind.Absolute, out var u) && !u.IsFile) return url;
            var path = Path.IsPathRooted(url) ? url : Path.Combine(AppContext.BaseDirectory, url);
            return new Uri(path).AbsoluteUri;
        }
        return string.IsNullOrEmpty(node.ImageName) ? null : ImageLocation(node.ImageName);
    }

    /// <summary>The file of an image name: a path, or a name in the app's Assets folder.</summary>
    private static string? ImageLocation(string name)
    {
        foreach (var folder in new[] { Path.Combine(AppContext.BaseDirectory, "Assets"), AppContext.BaseDirectory })
        {
            foreach (var ext in ImageExtensions)
            {
                var candidate = Path.Combine(folder, name + ext);
                if (File.Exists(candidate)) return new Uri(candidate).AbsoluteUri;
            }
        }
        return null;
    }

    // ---- Badges -----------------------------------------------------------------------------

    /// <summary>Its capsule doesn't grow with the size of text, so its number mustn't either.</summary>
    private static InfoBadge MakeBadge(string text, string? prominence = null)
    {
        var badge = new InfoBadge
        {
            Value = int.TryParse(text, out var n) ? n : -1, // -1: a dot
            IsTextScaleFactorEnabled = false,
            Tag = prominence,
        };
        // .badgeProminence: WinUI's own looks, which follow the theme.
        var look = prominence switch { "increased" => "Critical", "decreased" => "Informational", _ => null };
        if (look is not null && Application.Current.Resources.TryGetValue($"{look}{(badge.Value < 0 ? "Dot" : "Value")}InfoBadgeStyle", out var style)) badge.Style = (Style)style;
        return badge;
    }

    /// <summary>How the lines of a text lie; null for WinUI's way. <c>.writingDirectionBased</c>: at the side where its writing starts, which WinUI tells by the first letters of the whole text.</summary>
    private static TextAlignment? AlignmentOfLines(TepWinUIWidgetNode node) => node.TextAlignment switch
    {
        "center" => TextAlignment.Center,
        "trailing" => TextAlignment.Right,
        _ when node.AlignsByWriting => TextAlignment.DetectFromContent,
        null => null,
        _ => TextAlignment.Left,
    };

    private static bool IsTabContent(TepWinUIWidgetNode? parent) => parent?.Kind == "tabView";

    /// <summary>
    /// .badge on a TabView tab's content badges its navigation item; on any other view (list
    /// rows) an InfoBadge at the trailing edge (SyncShadow's overlay host).
    /// </summary>
    private void SyncBadges()
    {
        foreach (var node in _store.Nodes.Values)
        {
            if (node.Kind != "tabView" || !_elements.TryGetValue(node.Handle, out var el) || el is not NavigationView nav) continue;
            // The shown page is the first child. Its overlay may have been made before the node knew it was a tab's content.
            var page = node.SafeChildren.FirstOrDefault();
            if (_decorations.TryGetValue(page, out var d) && d.ShadowHost is { } host)
                foreach (var stale in host.Children.OfType<InfoBadge>().ToList()) host.Children.Remove(stale);
            var tabs = TabPaneOf(nav).Tabs;
            for (var i = 0; i < tabs.Count; i++)
            {
                var item = tabs[i];
                var text = node.TabBadges?.ElementAtOrDefault(i);
                if (string.IsNullOrEmpty(text)) text = i == node.SelectedIndex ? _store.Nodes.GetValueOrDefault(page)?.BadgeText : null;
                var current = item.InfoBadge is { } b ? (b.Value >= 0 ? b.Value.ToString() : "•") : null;
                var wanted = text is null ? null : (int.TryParse(text, out var n) ? n.ToString() : "•");
                if (current != wanted) item.InfoBadge = text is null ? null : MakeBadge(text);
            }
        }
    }
}
