using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using TepWinUI.Core;
using Windows.System;

namespace TepWinUI.Host;

/// Heights counted in lines: .lineLimit(2...4), .lineLimit(2, reservesSpace: true), and TextField(axis: .vertical).
public sealed partial class TepWinUIRenderer
{
    /// <summary>
    /// A field with several lines wraps, and is as high as its text. WinUI has that from these; only the
    /// most and the least height (<see cref="SetLines"/>) are for us.
    /// </summary>
    private static void SetGrows(TextBox box, bool grows)
    {
        if (box.AcceptsReturn == grows) return;
        box.AcceptsReturn = grows;
        box.TextWrapping = grows ? TextWrapping.Wrap : TextWrapping.NoWrap;
        ScrollViewer.SetVerticalScrollBarVisibility(box, grows ? ScrollBarVisibility.Auto : ScrollBarVisibility.Hidden);
    }

    /// <summary>Return submits if the app has an action for it. Shift-Return begins a line then, and Return does without one.</summary>
    private void SubmitWithReturn(ulong handle, TextBox box) => box.PreviewKeyDown += (_, e) =>
    {
        if (_isApplyingProperties || e.Key != VirtualKey.Enter || !box.AcceptsReturn) return;
        if (!_store.Nodes.TryGetValue(handle, out var node) || !node.ReturnSubmits) return;
        e.Handled = true;
        if (Microsoft.UI.Input.InputKeyboardSource.GetKeyStateForCurrentThread(VirtualKey.Shift).HasFlag(Windows.UI.Core.CoreVirtualKeyStates.Down))
        {
            var after = box.SelectionStart + 1;
            box.SelectedText = "\r";
            box.Select(after, 0);
        }
        else
        {
            ReportText(handle, box, WithoutHalfCharacters(WithNewlines(box.Text))); // TextChanged may still be to come
            _events.SendClick(handle);
        }
    };

    /// <summary>
    /// The least and the most height of a view that counts them in lines, on top of what a frame asks for.
    /// To be called when its font and its frame are set.
    /// </summary>
    private static void SetLines(TepWinUIWidgetNode node, FrameworkElement view)
    {
        var grows = view is TextBox && node.IsMultiline;
        if (!(grows || view is TextBlock or RichTextBlock)) return;
        var most = grows ? node.LineLimit : null; // a text has MaxLines
        if (node.MinLines is null && most is null) return;

        var sample = Sample(view);
        sample.UseLayoutRounding = false; // each line would be rounded up
        double Lines(int count)
        {
            sample.Text = "X";
            sample.Measure(new(double.PositiveInfinity, double.PositiveInfinity));
            var one = sample.DesiredSize.Height;
            sample.Text = "X\nX";
            sample.Measure(new(double.PositiveInfinity, double.PositiveInfinity));
            return one + (count - 1) * (sample.DesiredSize.Height - one);
        }

        // A box has its border only once it is in a window.
        var around = view is TextBox box ? box.Padding.Top + box.Padding.Bottom + (node.TextFieldStyle == "plain" ? 0 : 2) : 0;
        if (node.MinLines is int least)
        {
            var height = Lines(Math.Min(least, node.LineLimit ?? least)) + around;
            if (height > view.MinHeight) SetOptional(view, FrameworkElement.MinHeightProperty, height);
        }
        if (most is int greatest)
        {
            var height = Math.Max(view.MinHeight, Lines(greatest) + around);
            if (height < view.MaxHeight) SetOptional(view, FrameworkElement.MaxHeightProperty, height);
        }
    }

    /// <summary>A text that has the lines of <paramref name="view"/>.</summary>
    private static TextBlock Sample(FrameworkElement view) => view switch
    {
        TextBlock text => new TextBlock
        {
            FontFamily = text.FontFamily, FontSize = text.FontSize, FontWeight = text.FontWeight, FontStyle = text.FontStyle,
            IsTextScaleFactorEnabled = text.IsTextScaleFactorEnabled,
            LineHeight = text.LineHeight, LineStackingStrategy = text.LineStackingStrategy,
        },
        RichTextBlock text => new TextBlock
        {
            FontFamily = text.FontFamily, FontSize = text.FontSize, FontWeight = text.FontWeight, FontStyle = text.FontStyle,
            IsTextScaleFactorEnabled = text.IsTextScaleFactorEnabled,
            LineHeight = text.LineHeight, LineStackingStrategy = text.LineStackingStrategy,
        },
        // Without its font, a box has the lines of Segoe UI, but a text has lower ones.
        Control field => new TextBlock
        {
            FontFamily = new($"{field.FontFamily.Source}, Segoe UI"), FontSize = field.FontSize, FontWeight = field.FontWeight, FontStyle = field.FontStyle,
            IsTextScaleFactorEnabled = field.IsTextScaleFactorEnabled,
        },
        _ => new TextBlock(),
    };
}
