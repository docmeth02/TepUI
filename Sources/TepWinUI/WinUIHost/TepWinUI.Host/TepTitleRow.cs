using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Windows.Foundation;

namespace TepWinUI.Host;

/// <summary>
/// The title of a page, with its menu right after it and perhaps a subtitle below. A long title is trimmed, so the menu stays.
/// </summary>
public sealed class TepTitleRow : Panel
{
    private const double Gap = 4;

    public TextBlock Title { get; }
    private readonly TextBlock _subtitle = new() { TextTrimming = TextTrimming.CharacterEllipsis, TextWrapping = TextWrapping.NoWrap, Visibility = Visibility.Collapsed };

    public TepTitleRow(string? style)
    {
        Title = new TextBlock
        {
            TextTrimming = TextTrimming.CharacterEllipsis,
            TextWrapping = TextWrapping.NoWrap,
        };
        if (style is not null) Title.Style = (Style)Application.Current.Resources[style];
        Children.Add(Title);
        _subtitle.Style = (Style)Application.Current.Resources["BodyTextBlockStyle"];
        _subtitle.TextWrapping = TextWrapping.NoWrap;
        _subtitle.Opacity = 0.7;
        Children.Add(_subtitle);
        VerticalAlignment = VerticalAlignment.Center;
        HorizontalAlignment = HorizontalAlignment.Left;
    }

    public string? Subtitle
    {
        set
        {
            value ??= string.Empty;
            if (_subtitle.Text == value) return;
            _subtitle.Text = value;
            _subtitle.Visibility = value.Length > 0 ? Visibility.Visible : Visibility.Collapsed;
            ToolTipService.SetToolTip(_subtitle, value.Length > 0 ? value : null); // it may be trimmed
        }
    }

    public UIElement? Menu => Children.Count > 2 ? Children[2] : null;

    /// <summary>Only one row can have a menu at a time: take it from the other first.</summary>
    public void SetMenu(UIElement? menu)
    {
        if (ReferenceEquals(Menu, menu)) return;
        if (Children.Count > 2) Children.RemoveAt(2);
        if (menu is not null) Children.Add(menu);
    }

    protected override Size MeasureOverride(Size availableSize)
    {
        double after = 0, height = 0;
        if (Menu is { } menu)
        {
            menu.Measure(availableSize);
            after = Gap + menu.DesiredSize.Width;
            height = menu.DesiredSize.Height;
        }
        Title.Measure(new Size(Math.Max(0, availableSize.Width - after), availableSize.Height));
        _subtitle.Measure(availableSize);
        return new Size(Math.Max(Title.DesiredSize.Width + after, _subtitle.DesiredSize.Width),
            Math.Max(height, Title.DesiredSize.Height) + _subtitle.DesiredSize.Height);
    }

    protected override Size ArrangeOverride(Size finalSize)
    {
        var after = Menu is { } menu ? Gap + menu.DesiredSize.Width : 0;
        var width = Math.Max(0, Math.Min(Title.DesiredSize.Width, finalSize.Width - after));
        var line = Math.Max(0, finalSize.Height - _subtitle.DesiredSize.Height);
        Title.Arrange(new Rect(0, (line - Title.DesiredSize.Height) / 2, width, Title.DesiredSize.Height));
        _subtitle.Arrange(new Rect(0, line, Math.Min(_subtitle.DesiredSize.Width, finalSize.Width), _subtitle.DesiredSize.Height));
        if (after > 0)
        {
            var size = Menu!.DesiredSize;
            Menu.Arrange(new Rect(width + Gap, (line - size.Height) / 2, size.Width, size.Height));
        }
        return finalSize;
    }
}
