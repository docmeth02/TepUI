using Microsoft.UI.Xaml.Controls;
using Windows.Foundation;

namespace TepWinUI.Host;

/// <summary>
/// Hosts a GeometryReader, or a view that only tells its size. The content of a reader is made for the size that the reader had, such as a Canvas with a fixed frame. If that
/// is larger than what the reader is offered now, WinUI would make the reader as large as its content, and the app would
/// never hear the true size.
/// </summary>
public sealed class TepReaderHost : Grid
{
    /// <summary>True for a GeometryReader: what is in it says nothing about the height that it needs.</summary>
    internal bool HasFreeContent { get; init; }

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
