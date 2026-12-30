using Microsoft.UI.Xaml;
using TepWinUI.Core;

namespace TepWinUI.Host;

// Sections in stacks and lazy grids, and the views at the end of a LazyHStack that aren't built yet.
public sealed partial class TepWinUIRenderer
{
    private void SyncSectionParts(TepWinUIWidgetNode parent, IReadOnlyList<ulong> children)
    {
        foreach (var handle in children)
        {
            if (!_store.Nodes.TryGetValue(handle, out var node) || !_elements.TryGetValue(handle, out var element)) continue;
            if (node.LazyRows is { } columns && parent.Kind == "hStack" && _lazyColumns.TryAdd(columns.Group, 0))
                SetPlaceholderHeight(columns, (FrameworkElement)element);
            if (node.SectionPart is not { } part) continue;
            if (parent.Kind is "lazyVGrid" or "lazyHGrid") TepLazyGridPanel.SetIsWholeLine(element, part == "section");
            else TepStackLayoutPanel.SetPin(element, part switch
            {
                "header" => TepPin.Header, "footer" => TepPin.Footer,
                "pinnedHeader" => TepPin.PinnedHeader, "pinnedFooter" => TepPin.PinnedFooter, _ => TepPin.None,
            });
        }
    }
}
