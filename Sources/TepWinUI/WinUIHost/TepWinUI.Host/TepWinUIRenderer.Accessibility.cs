using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Automation.Peers;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using TepWinUI.Core;

namespace TepWinUI.Host;

public sealed partial class TepWinUIRenderer
{
    // What this pass has hidden from UI Automation, with each part's own setting, to put back.
    private readonly Dictionary<UIElement, Dictionary<DependencyObject, object>> _automationHidden = new();

    /// <summary>
    /// .accessibilityHidden(true) hides a view and everything inside it from assistive technology,
    /// as in SwiftUI, and so does an opacity of 0: those elements get AccessibilityView.Raw
    /// (strata-637.8).
    /// </summary>
    private void SyncAccessibilityHidden()
    {
        var hidden = new HashSet<UIElement>();
        if (_store.RootHandle is ulong root) CollectHidden(root, inherited: false, hidden, depth: 0);

        foreach (var (element, parts) in _automationHidden.Where(e => !hidden.Contains(e.Key)).ToList())
        {
            foreach (var (part, own) in parts)
            {
                if (own == DependencyProperty.UnsetValue) part.ClearValue(AutomationProperties.AccessibilityViewProperty);
                else part.SetValue(AutomationProperties.AccessibilityViewProperty, own);
            }
            _automationHidden.Remove(element);
        }
        var added = hidden.Where(e => !_automationHidden.ContainsKey(e)).ToList();
        if (added.Count == 0) return;
        foreach (var element in added) _automationHidden[element] = new();
        HidePartsOf(added);
        // A control's own parts (a selector bar's items) are elements of their own to UI
        // Automation, and a new control only has them after its first layout.
        added[0].DispatcherQueue.TryEnqueue(Microsoft.UI.Dispatching.DispatcherQueuePriority.Low, () => HidePartsOf(added));
    }

    private void HidePartsOf(List<UIElement> elements)
    {
        var tracked = new HashSet<DependencyObject>(_elements.Values);
        foreach (var element in elements)
        {
            if (_automationHidden.TryGetValue(element, out var parts)) HideParts(element, element, parts, tracked, depth: 0);
        }
    }

    private static void HideParts(DependencyObject part, UIElement owner, Dictionary<DependencyObject, object> parts, HashSet<DependencyObject> tracked, int depth)
    {
        // A view inside has its own entry.
        if (depth > 64 || (!ReferenceEquals(part, owner) && tracked.Contains(part))) return;
        if (part is UIElement && !parts.ContainsKey(part))
        {
            parts[part] = part.ReadLocalValue(AutomationProperties.AccessibilityViewProperty);
            part.SetValue(AutomationProperties.AccessibilityViewProperty, AccessibilityView.Raw);
        }
        for (int i = 0, count = VisualTreeHelper.GetChildrenCount(part); i < count; i++)
        {
            HideParts(VisualTreeHelper.GetChild(part, i), owner, parts, tracked, depth + 1);
        }
    }

    // The names SyncButtonNames gave, to tell them from an app's own.
    private readonly System.Runtime.CompilerServices.ConditionalWeakTable<UIElement, string> _spokenNames = new();

    /// <summary>
    /// UI Automation names a button by its content only when that is a string. One whose label is
    /// built from views (an icon and a text, a card, a row) is named by the texts in it, as
    /// SwiftUI does, unless it has an .accessibilityLabel.
    /// </summary>
    private void SyncButtonNames()
    {
        foreach (var node in _store.Nodes.Values)
        {
            if (node.CombinesChildren) NameCombined(node);
            var isTap = node.Kind == "group" && node.GestureKind == "tap";
            var isToggle = node.Kind == "toggle" && string.IsNullOrEmpty(node.Title);
            var isDisclosure = node.Kind == "disclosureGroup";
            var isStepper = node.Kind == "stepper";
            if (!(isTap || isToggle || isDisclosure || isStepper || node.Kind is "button" or "navigationLink" or "link" or "menu")) continue;
            // The label of a stepper without a title can go again, and its name with it.
            if (node.SafeChildren.Count == 0 && !(isStepper && string.IsNullOrEmpty(node.Title))) continue;
            if (!TryGetContentElement(node.Handle, out var element)) continue;
            if (element is Grid { Children: [TextBlock, ToggleSwitch toggleSwitch, ..] }) element = toggleSwitch;
            if (element is not (ToggleSwitch or Microsoft.UI.Xaml.Controls.Primitives.ToggleButton or Button or DropDownButton or HyperlinkButton or Expander or NumberBox or TepTapGestureHost)) continue;
            if (isTap && element is TepTapGestureHost host) host.IsLeftToItsView = HasFocusableView(node, depth: 0);
            var current = AutomationProperties.GetName(element);
            var isOurs = _spokenNames.TryGetValue(element, out var given) && given == current;
            // The name of a hidden label (NameHiddenLabel) makes way for the label.
            if (current.Length > 0 && !isOurs && !(isStepper && string.IsNullOrEmpty(node.AutomationName))) continue;
            var words = new List<string>();
            if (isTap && FirstSpokenLabel(node, depth: 0) is { } label) words.Add(label); // its parts are read on their own
            else if (isDisclosure && !string.IsNullOrEmpty(node.Title)) words.Add(node.Title); // WinUI takes over only the first title
            else if (isDisclosure) CollectSpokenText(node.SafeChildren[0], words, depth: 0); // its label; the rest is what it opens
            else if (node.Kind != "menu") foreach (var child in node.SafeChildren) CollectSpokenText(child, words, depth: 0);
            else if (string.IsNullOrEmpty(node.Title) && node.SafeChildren.Count >= 2) CollectSpokenText(node.SafeChildren[^1], words, depth: 0); // its label; the rest are its items
            var name = string.Join(", ", words);
            if (name == current) continue;
            if (name.Length == 0) element.ClearValue(AutomationProperties.NameProperty);
            else AutomationProperties.SetName(element, name);
            _spokenNames.AddOrUpdate(element, name);
            // The focus is on the field in a NumberBox, which takes over a new name but not that there is none.
            if (name.Length == 0 && element is NumberBox)
                foreach (var field in Descendants(element).OfType<TextBox>()) field.ClearValue(AutomationProperties.NameProperty);
        }
    }

    /// <summary>
    /// .accessibilityElement(children: .combine): one element named by the texts and values in it, which CollectHidden
    /// takes out on their own. The controls in it stay, as UI Automation has no place for their actions elsewhere.
    /// </summary>
    private void NameCombined(TepWinUIWidgetNode node)
    {
        if (!string.IsNullOrEmpty(node.AutomationName) || !TryGetContentElement(node.Handle, out var element)) return;
        var words = new List<string>();
        foreach (var child in node.SafeChildren) CollectSpokenText(child, words, depth: 0, inCombined: true);
        var name = string.Join(", ", words);
        if (name != AutomationProperties.GetName(element)) AutomationProperties.SetName(element, name);
    }

    /// <summary>What a person can act on, and so what stays an element of its own in a combined view.</summary>
    private static bool IsActedOn(TepWinUIWidgetNode node, UIElement? element) =>
        node.IsFocusable || element is Control and not ScrollViewer and not UserControl or TepTapGestureHost or TepActionHost;

    private bool HasFocusableView(TepWinUIWidgetNode view, int depth)
    {
        if (depth > 64) return false;
        foreach (var child in view.SafeChildren)
        {
            if (!_store.Nodes.TryGetValue(child, out var node) || node.AccessibilityHidden || node.Opacity <= 0) continue;
            if (node.IsFocusable || HasFocusableView(node, depth + 1)) return true;
        }
        return false;
    }

    /// <summary>The first .accessibilityLabel inside a view.</summary>
    private string? FirstSpokenLabel(TepWinUIWidgetNode view, int depth)
    {
        if (depth > 64) return null;
        foreach (var child in view.SafeChildren)
        {
            if (!_store.Nodes.TryGetValue(child, out var node) || node.AccessibilityHidden || node.Opacity <= 0) continue;
            if (!string.IsNullOrEmpty(node.AutomationName)) return node.AutomationName;
            if (FirstSpokenLabel(node, depth + 1) is { } inner) return inner;
        }
        return null;
    }

    private void CollectSpokenText(ulong handle, List<string> words, int depth, bool inCombined = false)
    {
        if (depth > 64 || !_store.Nodes.TryGetValue(handle, out var node) || node.AccessibilityHidden || node.Opacity <= 0) return;
        if (inCombined && IsActedOn(node, ContentOrNull(handle))) return;
        var isLabeled = !string.IsNullOrEmpty(node.AutomationName);
        if (isLabeled) words.Add(node.AutomationName!); // an .accessibilityLabel stands for the view and what is in it
        else if (node.Kind == "text" && !string.IsNullOrWhiteSpace(node.SpokenText)) words.Add(node.SpokenText);
        if (inCombined && !string.IsNullOrEmpty(node.AccessibilityValue)) words.Add(node.AccessibilityValue);
        if (isLabeled) return;
        foreach (var child in node.SafeChildren) CollectSpokenText(child, words, depth + 1, inCombined);
    }

    private UIElement? ContentOrNull(ulong handle) => TryGetContentElement(handle, out var element) ? element : null;

    private void CollectHidden(ulong handle, bool inherited, HashSet<UIElement> hidden, int depth, bool isCombined = false)
    {
        if (depth > 256 || !_store.Nodes.TryGetValue(handle, out var node)) return;
        var isHidden = inherited || node.AccessibilityHidden || node.Opacity <= 0;
        if ((isHidden || isCombined) && _elements.TryGetValue(handle, out var element))
        {
            hidden.Add(element);
            var content = ContentElementOf(handle, element);
            if (!ReferenceEquals(content, element)) hidden.Add(content);
        }
        // What combines the views in it says what they say. Those to act on keep their own element, and what is in them.
        var combines = node.CombinesChildren || isCombined;
        foreach (var child in node.SafeChildren)
        {
            var isInside = combines && _store.Nodes.TryGetValue(child, out var view) && !IsActedOn(view, ContentOrNull(child));
            CollectHidden(child, isHidden || node.ReadsOnlyItsLabel, hidden, depth + 1, isInside);
        }
    }
}
