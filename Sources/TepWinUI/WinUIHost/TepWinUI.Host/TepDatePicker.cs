using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;

namespace TepWinUI.Host;

/// <summary>
/// DatePicker: the day, the time, or both side by side, in the person's time zone. WinUI has a control for each,
/// and neither knows of the other's half or, for the time, of a least and a latest one.
/// </summary>
internal sealed partial class TepDatePicker : UserControl
{
    private readonly CalendarDatePicker _day = new();
    private readonly TimePicker _time = new() { VerticalAlignment = VerticalAlignment.Bottom };
    private readonly Action<double> _chosen;
    private DateTime _shown;
    private DateTime? _least, _latest;
    private bool _isShowing;

    /// <param name="chosen">Gets what a person chose, in seconds since 1970.</param>
    public TepDatePicker(Action<double> chosen)
    {
        _chosen = chosen;
        IsTabStop = false;
        Content = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8, Children = { _day, _time } };
        _day.DateChanged += (_, e) =>
        {
            // A second click on the chosen day takes it away. A date is always there, so it comes back.
            if (e.NewDate is { } day) Choose(day.LocalDateTime.Date + _shown.TimeOfDay);
            else Show(_shown);
        };
        _time.TimeChanged += (_, e) => Choose(_shown.Date + e.NewTime);
    }

    public void Configure(string? label, string? name, double seconds, double? least, double? latest, bool hasDay, bool hasTime)
    {
        (_least, _latest) = (Local(least), Local(latest));
        _day.Visibility = hasDay ? Visibility.Visible : Visibility.Collapsed;
        _time.Visibility = hasTime ? Visibility.Visible : Visibility.Collapsed;
        _day.Header = hasDay ? label : null;
        _time.Header = hasDay ? null : label;
        AutomationProperties.SetName(_day, name ?? string.Empty);
        AutomationProperties.SetName(_time, name ?? string.Empty);
        Show(Local(seconds)!.Value);
    }

    private void Choose(DateTime wanted)
    {
        if (_isShowing) return;
        if (_least is { } least && wanted < least) wanted = least;
        if (_latest is { } latest && wanted > latest) wanted = latest;
        var isNew = wanted != _shown;
        Show(wanted);
        if (isNew) _chosen(new DateTimeOffset(wanted).ToUnixTimeSeconds());
    }

    private void Show(DateTime date)
    {
        _shown = date;
        _isShowing = true;
        try
        {
            // By themselves the days go a hundred years back and ahead.
            var (first, last) = (_least ?? DateTime.Today.AddYears(-100), _latest ?? DateTime.Today.AddYears(100));
            _day.MinDate = Day(first < date ? first : date);
            _day.MaxDate = Day(last > date ? last : date);
            _day.Date = Day(date);
            _time.Time = date.TimeOfDay;
        }
        finally { _isShowing = false; }
    }

    // At noon no change to or from summer time makes it another day.
    private static DateTimeOffset Day(DateTime date) => new(date.Date.AddHours(12));

    private static DateTime? Local(double? seconds) => seconds is not { } value ? null
        : DateTimeOffset.FromUnixTimeSeconds((long)Math.Clamp(value, FirstSecond, LastSecond)).LocalDateTime;

    // The years 1601 to 9998, which Windows' calendars know; an app's own range may be without an end.
    private const double FirstSecond = -11_644_000_000, LastSecond = 253_370_000_000;
}
