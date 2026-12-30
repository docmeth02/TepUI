using Microsoft.UI.Input;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Documents;
using Microsoft.UI.Xaml.Input;
using Windows.Foundation;

namespace TepWinUI.Host;

/// <summary>
/// A triple click in a text that can be selected takes the paragraph, as in SwiftUI and in the text fields of
/// Windows. A <c>TextBlock</c> only knows the word of a double click, and drops it at the third one.
/// </summary>
internal static class TepTripleClick
{
    private static readonly DependencyProperty IsFollowedProperty = DependencyProperty.RegisterAttached(
        "IsFollowed", typeof(bool), typeof(TepTripleClick), new PropertyMetadata(false));

    /// <summary>Follows a TextBlock or RichTextBlock, once.</summary>
    public static void Follow(FrameworkElement text)
    {
        if ((bool)text.GetValue(IsFollowedProperty)) return;
        text.SetValue(IsFollowedProperty, true);
        var (clicks, lastTime, lastPlace) = (0, 0UL, default(Point));
        text.AddHandler(UIElement.PointerPressedEvent, new PointerEventHandler((_, e) =>
        {
            var point = e.GetCurrentPoint(text);
            if (e.Pointer.PointerDeviceType != PointerDeviceType.Mouse || !point.Properties.IsLeftButtonPressed)
            {
                clicks = 0;
                return;
            }
            // Timestamps are in microseconds.
            var follows = point.Timestamp - lastTime <= GetDoubleClickTime() * 1000UL
                && Math.Abs(point.Position.X - lastPlace.X) <= 4 && Math.Abs(point.Position.Y - lastPlace.Y) <= 4;
            (clicks, lastTime, lastPlace) = (follows ? clicks + 1 : 1, point.Timestamp, point.Position);
        }), handledEventsToo: true);
        text.AddHandler(UIElement.PointerReleasedEvent, new PointerEventHandler((_, _) =>
        {
            if (clicks != 3) return;
            clicks = 0;
            // The text does its own selecting first.
            text.DispatcherQueue.TryEnqueue(() => SelectParagraph(text));
        }), handledEventsToo: true);
    }

    [System.Runtime.InteropServices.DllImport("user32.dll")]
    private static extern uint GetDoubleClickTime();

    private static void SelectParagraph(FrameworkElement text)
    {
        switch (text)
        {
            case TextBlock { IsTextSelectionEnabled: true, SelectionStart: { } at } block:
                var (start, end) = Around(block.Inlines, at, block.ContentStart, block.ContentEnd);
                block.Select(start, end);
                break;
            case RichTextBlock { IsTextSelectionEnabled: true, SelectionStart: { } at } block:
                var paragraph = block.Blocks.OfType<Paragraph>().LastOrDefault(p => p.ContentStart.Offset <= at.Offset);
                if (paragraph is null) return;
                (start, end) = Around(paragraph.Inlines, at, paragraph.ContentStart, paragraph.ContentEnd);
                block.Select(start, end);
                break;
        }
    }

    /// <summary>From the line break before a place to the one after it.</summary>
    private static (TextPointer Start, TextPointer End) Around(InlineCollection inlines, TextPointer at, TextPointer start, TextPointer end)
    {
        var isPast = false;
        foreach (var (before, after) in Breaks(inlines))
        {
            if (after.Offset <= at.Offset) start = after;
            else if (!isPast) (end, isPast) = (before, true);
        }
        return (start, end);
    }

    private static IEnumerable<(TextPointer Before, TextPointer After)> Breaks(IEnumerable<Inline> inlines)
    {
        foreach (var inline in inlines)
        {
            if (inline is LineBreak) yield return (inline.ElementStart, inline.ElementEnd);
            else if (inline is Span span)
            {
                foreach (var found in Breaks(span.Inlines)) yield return found;
            }
            else if (inline is Run { Text: { } run })
            {
                for (var i = run.IndexOf('\n'); i >= 0; i = run.IndexOf('\n', i + 1))
                {
                    var before = i > 0 && run[i - 1] == '\r' ? i - 1 : i;
                    if (inline.ContentStart.GetPositionAtOffset(before, LogicalDirection.Forward) is { } left
                        && inline.ContentStart.GetPositionAtOffset(i + 1, LogicalDirection.Forward) is { } right) yield return (left, right);
                }
            }
        }
    }
}
