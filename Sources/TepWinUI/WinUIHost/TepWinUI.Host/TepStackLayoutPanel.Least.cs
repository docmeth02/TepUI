using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Controls.Primitives;

namespace TepWinUI.Host;

public sealed partial class TepStackLayoutPanel
{
    /// <summary>
    /// The least height a view that was just measured without a limit can be given before a line of text or a
    /// control in it is cut: one line for a text, all of it for a control, and what their children need for
    /// stacks and layers. 0 for views that can be any height: scroll views, lists, pictures and shapes.
    /// A view with a height of its own (<c>.frame(height:)</c>) keeps all of it, one with a minimum at least that.
    /// </summary>
    internal static double LeastHeight(UIElement element)
    {
        if (element.Visibility != Visibility.Visible) return 0;
        var natural = element.DesiredSize.Height;
        var view = element as FrameworkElement;
        if (natural <= 0 || GetKeepsLength(element) || view?.Height >= 0) return natural;
        var minimum = view is { MinHeight: > 0 } ? view.MinHeight + view.Margin.Top + view.Margin.Bottom : 0;
        return Math.Min(natural, Math.Max(minimum, element switch
        {
            TextBlock text => OneLine(natural, text.BaselineOffset, text.Margin),
            RichTextBlock text => OneLine(natural, text.BaselineOffset, text.Margin),
            FontIcon or TepShrinkHost => natural,
            // A ViewThatFits has to be offered the lower height to choose another view.
            TepProposalHost => 0,
            // What is in a GeometryReader is made for the size it had, and an overlay takes the size of its view.
            TepReaderHost { HasFreeContent: true } => 0,
            TepModifiedViewPanel modified => modified.View is { } alone ? Around(alone, natural) : 0,
            TepLayoutPanel { Heights: { } heights } => heights.Least,
            ButtonBase { Content: FrameworkElement content } => Around(content, natural),
            ButtonBase or TepSelectorBar or ComboBox or ToggleSwitch or Slider or PasswordBox or TextBox { AcceptsReturn: false } => natural,
            TepStackLayoutPanel { IsVertical: true } stack => Stacked(stack),
            Border { Child: { } child } => Around(child, natural),
            TepStackLayoutPanel or Grid => Highest((Panel)element),
            _ => 0,
        }));
    }

    /// <summary>
    /// The height of a text's first line. WinUI doesn't tell it, only where its baseline is, about four fifths
    /// down: a text less than two baselines high has one line, and needs all of its height.
    /// </summary>
    private static double OneLine(double natural, double baseline, Thickness around)
    {
        var margin = around.Top + around.Bottom;
        return natural - margin < 2 * baseline ? natural : 1.3 * baseline + margin;
    }

    /// <summary>
    /// The height of the lines that a text shows in <paramref name="height"/>: WinUI takes all of what it is offered.
    /// At least one, and <paramref name="height"/> itself where the lines aren't equally high.
    /// </summary>
    private static double WholeLines(TextBlock text, double height)
    {
        var line = text.ContentStart.GetCharacterRect(Microsoft.UI.Xaml.Documents.LogicalDirection.Forward).Height;
        if (line <= 0 || text.Inlines.Count > 1) return height;
        var around = text.Margin.Top + text.Margin.Bottom + text.Padding.Top + text.Padding.Bottom;
        // WinUI rounds the height of all lines, not of each: two of 17.3 are 34.
        return Math.Min(height, Math.Max(1, Math.Floor((height - around + 1) / line)) * line + around);
    }

    /// <summary>What a view's own padding and border add to the least height of the one view in it.</summary>
    private static double Around(UIElement content, double natural) =>
        Math.Max(0, natural - content.DesiredSize.Height) + LeastHeight(content);

    private static double Stacked(TepStackLayoutPanel stack)
    {
        var children = stack.VisibleChildren();
        return children.Sum(c => Math.Max(LeastHeight(c), GetFlexible(c) ? GetMinLength(c) : 0)) +
               stack.Spacing * Math.Max(0, children.Count - 1) + stack.Margin.Top + stack.Margin.Bottom;
    }

    private static double Highest(Panel layers)
    {
        var padding = layers is Grid grid ? grid.Padding.Top + grid.Padding.Bottom + grid.BorderThickness.Top + grid.BorderThickness.Bottom : 0;
        return layers.ChildrenNow().Select(LeastHeight).DefaultIfEmpty(0).Max() + padding + layers.Margin.Top + layers.Margin.Bottom;
    }
}
