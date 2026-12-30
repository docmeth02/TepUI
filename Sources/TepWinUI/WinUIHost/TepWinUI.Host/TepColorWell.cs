using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Windows.UI;

namespace TepWinUI.Host;

/// <summary>ColorPicker: its label and a button in the chosen color, which opens WinUI's palette.</summary>
internal sealed partial class TepColorWell : UserControl
{
    private readonly TextBlock _label = new() { VerticalAlignment = VerticalAlignment.Center };
    private readonly Border _swatch = new() { Width = 28, Height = 16, CornerRadius = new CornerRadius(3) };
    private readonly DropDownButton _button = new() { Padding = new Thickness(8, 6, 8, 6) };
    private readonly ColorPicker _palette = new() { IsMoreButtonVisible = false };
    private bool _isShowing;

    /// <param name="chosen">Gets the color a person chose, as #AARRGGBB.</param>
    public TepColorWell(Action<string> chosen)
    {
        IsTabStop = false;
        _button.Content = _swatch;
        _button.Flyout = new Flyout { Content = _palette };
        Content = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8, Children = { _label, _button } };
        _palette.ColorChanged += (_, e) =>
        {
            if (_isShowing) return;
            var c = e.NewColor;
            _swatch.Background = new SolidColorBrush(c);
            chosen($"#{c.A:X2}{c.R:X2}{c.G:X2}{c.B:X2}");
        };
    }

    public void Configure(string? label, string? name, Color? color, bool hasOpacity)
    {
        _label.Text = label ?? string.Empty;
        _label.Visibility = label is null ? Visibility.Collapsed : Visibility.Visible;
        AutomationProperties.SetName(_button, name ?? string.Empty);
        _palette.IsAlphaEnabled = hasOpacity;
        if (color is not { } shown) return;
        _isShowing = true;
        try
        {
            _swatch.Background = new SolidColorBrush(shown);
            if (_palette.Color != shown) _palette.Color = shown;
        }
        finally { _isShowing = false; }
    }
}
