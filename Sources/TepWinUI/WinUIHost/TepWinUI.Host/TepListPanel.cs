using Microsoft.UI.Xaml.Automation.Peers;
using Microsoft.UI.Xaml.Automation.Provider;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;

namespace TepWinUI.Host;

/// <summary>The rows of a List. For a screen reader it is the list: a ScrollViewer can't be one.</summary>
internal sealed partial class TepListPanel : StackPanel
{
    /// <summary>All rows, also those not built yet.</summary>
    public int RowCount { get; set; }
    public bool SelectsSeveral { get; set; }

    protected override AutomationPeer OnCreateAutomationPeer() => new Peer(this);

    public static TepListPanel? Around(TepListRow row)
    {
        var at = VisualTreeHelper.GetParent(row);
        while (at is not null and not TepListPanel) at = VisualTreeHelper.GetParent(at);
        return at as TepListPanel;
    }

    private static IEnumerable<TepListRow> Rows(Microsoft.UI.Xaml.DependencyObject at)
    {
        for (var i = 0; i < VisualTreeHelper.GetChildrenCount(at); i++)
        {
            var child = VisualTreeHelper.GetChild(at, i);
            if (child is TepListRow { IsPlain: false } row) yield return row;
            else if (child is not TepListPanel)
                foreach (var inside in Rows(child)) yield return inside;
        }
    }

    private sealed partial class Peer(TepListPanel owner) : FrameworkElementAutomationPeer(owner), ISelectionProvider
    {
        protected override AutomationControlType GetAutomationControlTypeCore() => AutomationControlType.List;
        protected override string GetClassNameCore() => nameof(TepListPanel);

        // The app names the view that scrolls.
        protected override string GetNameCore() =>
            base.GetNameCore() is { Length: > 0 } name ? name
            : owner.Parent is ScrollViewer list ? Microsoft.UI.Xaml.Automation.AutomationProperties.GetName(list) : "";

        protected override object? GetPatternCore(PatternInterface pattern) =>
            pattern == PatternInterface.Selection && Rows(owner).Any() ? this : base.GetPatternCore(pattern);

        public bool CanSelectMultiple => owner.SelectsSeveral;
        public bool IsSelectionRequired => false;

        /// <summary>Of the rows that are built.</summary>
        public IRawElementProviderSimple[] GetSelection() =>
            Rows(owner).Where(row => row.IsSelected).Select(row => ProviderFromPeer(CreatePeerForElement(row))).ToArray();
    }
}
