extension Reconciler {
    /// The `.navigationTitle` of the page that the window shows: in a stack the top one, in a split view that of the
    /// detail and else of the middle column, in a tab view that of the selected tab. What is over the page doesn't count.
    var shownPageTitle: String? {
        var waiting = [rootNode].compactMap { $0 }
        while let node = waiting.popLast() {
            if let properties = node.lastDescriptor?.properties {
                if (properties.opacity ?? 1) <= 0.001 { continue }
                if let title = properties.navigationTitle, !title.isEmpty { return title }
            }
            // The last one is looked at first.
            waiting += node.childrenOfPage
        }
        return nil
    }
}

extension ViewNode {
    fileprivate var childrenOfPage: [ViewNode] {
        let shown = presentedChildren ?? children
        if isAttachedPresentation || lastDescriptor?.kind == .tabView { return Array(shown.prefix(1)) }
        guard lastDescriptor?.kind == .navigationSplitView else { return shown.reversed() }
        return lastDescriptor?.properties.splitColumns?.hasPrefix("sidebar") == true ? Array(shown.dropFirst()) : shown
    }
}

extension WidgetDescriptor {
    /// Whether the window can show another page title now that a widget is this instead of `old`.
    func changesPageTitle(from old: WidgetDescriptor?) -> Bool {
        if [.tabView, .navigationStack, .navigationSplitView].contains(kind) { return true }
        func isHidden(_ descriptor: WidgetDescriptor?) -> Bool { (descriptor?.properties.opacity ?? 1) <= 0.001 }
        return properties.navigationTitle != old?.properties.navigationTitle || isHidden(self) != isHidden(old)
    }
}
