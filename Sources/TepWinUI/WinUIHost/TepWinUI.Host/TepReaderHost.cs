using Microsoft.UI.Xaml.Controls;
using Windows.Foundation;

namespace TepWinUI.Host;

/// <summary>
/// Hosts a GeometryReader. Its content is made for the size that the reader had, such as a Canvas with a fixed frame. If that
/// is larger than what the reader is offered now, WinUI would make the reader as large as its content, and the app would
/// never hear the true size.
/// </summary>
public sealed class TepReaderHost : Grid
{
    protected override Size MeasureOverride(Size availableSize)
    {
        var size = base.MeasureOverride(availableSize);
        return new Size(Math.Min(size.Width, availableSize.Width), Math.Min(size.Height, availableSize.Height));
    }

    protected override Size ArrangeOverride(Size finalSize)
    {
        base.ArrangeOverride(finalSize);
        return finalSize;
    }
}
