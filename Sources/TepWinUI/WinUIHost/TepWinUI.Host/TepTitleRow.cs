using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Windows.Foundation;

namespace TepWinUI.Host;

/// <summary>The title of a page, with its menu right after it. A long title is trimmed, so the menu stays.</summary>
public sealed class TepTitleRow : Panel
{
    private const double Gap = 4;

    public TextBlock Title { get; }

    public TepTitleRow(string? style)
    {
        Title = new TextBlock
        {
            TextTrimming = TextTrimming.CharacterEllipsis,
            TextWrapping = TextWrapping.NoWrap,
        };
        if (style is not null) Title.Style = (Style)Application.Current.Resources[style];
        Children.Add(Title);
        VerticalAlignment = VerticalAlignment.Center;
        HorizontalAlignment = HorizontalAlignment.Left;
    }

    public UIElement? Menu { get; private set; }

    /// <summary>The smaller line below the title; null until a page has one.</summary>
    public TextBlock? Subtitle { get; private set; }

    private Microsoft.UI.Xaml.Media.Brush? _color;

    /// <summary>Of both lines; null for the theme's.</summary>
    public Microsoft.UI.Xaml.Media.Brush? Color
    {
        set
        {
            _color = value;
            foreach (var line in new[] { Title, Subtitle })
            {
                if (value is null) line?.ClearValue(TextBlock.ForegroundProperty);
                else if (line is not null) line.Foreground = value;
            }
        }
    }

    public void SetSubtitle(string? text)
    {
        if (Subtitle is null)
        {
            if (string.IsNullOrEmpty(text)) return;
            Subtitle = new TextBlock
            {
                TextTrimming = TextTrimming.CharacterEllipsis,
                TextWrapping = TextWrapping.NoWrap,
                Style = (Style)Application.Current.Resources["CaptionTextBlockStyle"],
                Opacity = 0.75, // of the title's color, in either theme
            };
            if (_color is not null) Subtitle.Foreground = _color;
            Children.Add(Subtitle);
        }
        Subtitle.Text = text ?? string.Empty;
        Subtitle.Visibility = string.IsNullOrEmpty(text) ? Visibility.Collapsed : Visibility.Visible;
    }

    /// <summary>Only one row can have a menu at a time: take it from the other first.</summary>
    public void SetMenu(UIElement? menu)
    {
        if (ReferenceEquals(Menu, menu)) return;
        if (Menu is not null) Children.Remove(Menu);
        Menu = menu;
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
        var (width, texts) = (Title.DesiredSize.Width + after, Title.DesiredSize.Height);
        if (Subtitle is { } subtitle)
        {
            subtitle.Measure(availableSize);
            width = Math.Max(width, subtitle.DesiredSize.Width);
            texts += subtitle.DesiredSize.Height;
        }
        return new Size(width, Math.Max(height, texts));
    }

    protected override Size ArrangeOverride(Size finalSize)
    {
        var after = Menu is { } menu ? Gap + menu.DesiredSize.Width : 0;
        var width = Math.Max(0, Math.Min(Title.DesiredSize.Width, finalSize.Width - after));
        var below = Subtitle?.DesiredSize.Height ?? 0;
        var top = (finalSize.Height - Title.DesiredSize.Height - below) / 2;
        Title.Arrange(new Rect(0, top, width, Title.DesiredSize.Height));
        Subtitle?.Arrange(new Rect(0, top + Title.DesiredSize.Height, finalSize.Width, below));
        if (after > 0)
        {
            var size = Menu!.DesiredSize;
            Menu.Arrange(new Rect(width + Gap, (finalSize.Height - size.Height) / 2, size.Width, size.Height));
        }
        return finalSize;
    }
}
