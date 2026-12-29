using System.Runtime.CompilerServices;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Controls.Primitives;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Media;
using TepWinUI.Core;
using Windows.System;

namespace TepWinUI.Host;

/// <summary>Properties that a modifier may set and later stop setting, and keyboard shortcuts.</summary>
public sealed partial class TepWinUIRenderer
{
    /// <summary>What an element's properties were before a modifier first set them.</summary>
    private static readonly ConditionalWeakTable<DependencyObject, Dictionary<DependencyProperty, object>> _beforeModifiers = new();

    /// <summary>
    /// Sets a property that a modifier gives a value, or, once it no longer does
    /// (<c>.frame(width: isWide ? 300 : nil)</c>), puts back what the element had before.
    /// A property no modifier has set is left alone: other code may own it.
    /// </summary>
    private static void SetOptional(DependencyObject element, DependencyProperty property, object? value)
    {
        if (value is not null)
        {
            var before = _beforeModifiers.GetOrCreateValue(element);
            if (!before.ContainsKey(property)) before[property] = element.ReadLocalValue(property);
            element.SetValue(property, value);
        }
        else if (_beforeModifiers.TryGetValue(element, out var before) && before.Remove(property, out var original))
        {
            if (original == DependencyProperty.UnsetValue) element.ClearValue(property);
            else element.SetValue(property, original);
        }
    }

    private static string? NonEmpty(string? text) => string.IsNullOrEmpty(text) ? null : text;

    /// <summary>
    /// The key a SwiftUI shortcut character stands for. Punctuation is by its place on a US
    /// keyboard, for which Windows has key codes but no names.
    /// </summary>
    internal static VirtualKey? KeyFor(char character) => char.ToUpperInvariant(character) switch
    {
        >= 'A' and <= 'Z' and var letter => VirtualKey.A + (letter - 'A'),
        >= '0' and <= '9' and var digit => VirtualKey.Number0 + (digit - '0'),
        '\r' or '\n' => VirtualKey.Enter,
        '\u001B' => VirtualKey.Escape,
        '\t' => VirtualKey.Tab,
        ' ' => VirtualKey.Space,
        // .delete is the key above Return, which deletes on a Mac. On Windows the Delete key does.
        '\u007F' or '\b' or '\uF728' => VirtualKey.Delete,
        '\uF700' => VirtualKey.Up,
        '\uF701' => VirtualKey.Down,
        '\uF702' => VirtualKey.Left,
        '\uF703' => VirtualKey.Right,
        '\uF729' => VirtualKey.Home,
        '\uF72B' => VirtualKey.End,
        '\uF72C' => VirtualKey.PageUp,
        '\uF72D' => VirtualKey.PageDown,
        >= '\uF704' and <= '\uF71B' and var function => VirtualKey.F1 + (function - '\uF704'),
        ';' => (VirtualKey)186,
        '=' or '+' => (VirtualKey)187,
        ',' => (VirtualKey)188,
        '-' => (VirtualKey)189,
        '.' => (VirtualKey)190,
        '/' or '?' => (VirtualKey)191,
        '`' => (VirtualKey)192,
        '[' => (VirtualKey)219,
        '\\' => (VirtualKey)220,
        ']' => (VirtualKey)221,
        '\'' => (VirtualKey)222,
        _ => null,
    };

    private void ApplyKeyboardAccelerator(UIElement element, string? key, IReadOnlyList<string>? modifiers)
    {
        element.KeyboardAccelerators.Clear();
        if (string.IsNullOrEmpty(key) || KeyFor(key[0]) is not { } vk) return;

        var mods = VirtualKeyModifiers.None;
        var names = "";
        foreach (var m in modifiers ?? Array.Empty<string>())
        {
            if (m == "Control") { mods |= VirtualKeyModifiers.Control; names += "Ctrl+"; }
            if (m == "Shift") { mods |= VirtualKeyModifiers.Shift; names += "Shift+"; }
            if (m == "Menu") { mods |= VirtualKeyModifiers.Menu; names += "Alt+"; }
        }
        var accelerator = new KeyboardAccelerator { Key = vk, Modifiers = mods };
        if (element is ButtonBase && IsPlainEscape(accelerator)) accelerator.Invoked += PressCancelButton;
        element.KeyboardAccelerators.Add(accelerator);
        // Windows would show a punctuation key by its number, and a menu with one stops the app as it opens
        // unless the item has no tip of its own. A menu item shows its keys anyway, so it needs no tip with them.
        var unnamed = (int)vk >= 186;
        if (element is MenuFlyoutItem item) SetOptional(item, MenuFlyoutItem.KeyboardAcceleratorTextOverrideProperty, unnamed ? names + key[0] : null);
        SetOptional(element, UIElement.KeyboardAcceleratorPlacementModeProperty, unnamed || element is MenuFlyoutItem ? KeyboardAcceleratorPlacementMode.Hidden : null);
    }

    /// <summary>
    /// The button that Escape presses in this element's window or dialog: the first in the tree's order that is enabled
    /// and has the shortcut, wherever the focus is, as on a Mac. It goes before every .onExitCommand.
    /// </summary>
    private static ButtonBase? CancelButton(DependencyObject from) => ButtonWith(VirtualKey.Escape, from);

    private static ButtonBase? ButtonWith(VirtualKey key, DependencyObject from)
    {
        ButtonBase? First(DependencyObject at)
        {
            if (at is UIElement { Visibility: Visibility.Collapsed }) return null;
            if (at is ButtonBase { IsEnabled: true } button && button.KeyboardAccelerators.Any(a => IsPlain(a, key))) return button;
            for (int i = 0, count = VisualTreeHelper.GetChildrenCount(at); i < count; i++)
            {
                if (First(VisualTreeHelper.GetChild(at, i)) is { } found) return found;
            }
            return null;
        }
        while (VisualTreeHelper.GetParent(from) is { } parent) from = parent;
        return First(from);
    }

    private static bool IsPlainEscape(KeyboardAccelerator accelerator) => IsPlain(accelerator, VirtualKey.Escape);

    private static bool IsPlain(KeyboardAccelerator accelerator, VirtualKey key) =>
        accelerator is { IsEnabled: true, Modifiers: VirtualKeyModifiers.None } && accelerator.Key == key;

    /// <summary>
    /// Return in a field of one line submits it and presses the default button, as on a Mac. Windows leaves out shortcuts
    /// without Ctrl or Alt while a field has the focus.
    /// </summary>
    private void SubmitWithEnter(ulong handle, Control field, Func<string> text, bool isFirst = false)
    {
        // A field with several lines would begin a new one, which it does with Shift.
        if (isFirst) field.PreviewKeyDown += (_, e) => e.Handled |= Submit(e);
        else field.KeyDown += (_, e) => Submit(e);

        bool Submit(KeyRoutedEventArgs e)
        {
            if (_isApplyingProperties || e.Handled || e.Key != VirtualKey.Enter || HasModifier()) return false;
            // TextChanged for the last keys may still be to come, after the text was submitted.
            ReportText(handle, field, WithoutHalfCharacters(text()));
            var button = ButtonWith(VirtualKey.Enter, field);
            _events.SendClick(handle);
            if (button is null) return true;
            e.Handled = true;
            PressButton(button);
            return true;
        }
    }

    /// <summary>How high a field that grows with its lines can get.</summary>
    private static double? HeightOfLines(TepWinUIWidgetNode node, FrameworkElement element) =>
        node is { Kind: "textField", IsMultiline: true, LineLimit: int lines and > 0 } && element is TextBox box
            ? Math.Ceiling(lines * box.FontSize * 1.34) + 13 : null;

    private static bool HasModifier() => new[] { VirtualKey.Control, VirtualKey.Shift, VirtualKey.Menu }.Any(key =>
        Microsoft.UI.Input.InputKeyboardSource.GetKeyStateForCurrentThread(key).HasFlag(Windows.UI.Core.CoreVirtualKeyStates.Down));

    private void PressButton(ButtonBase button)
    {
        foreach (var (handle, element) in _elements)
        {
            if (!ReferenceEquals(element, button)) continue;
            _events.SendClick(handle);
            return;
        }
    }

    /// <summary>Windows gives a shortcut that two buttons have to the one nearest the focus.</summary>
    private void PressCancelButton(KeyboardAccelerator sender, KeyboardAcceleratorInvokedEventArgs args)
    {
        if (CancelButton(args.Element) is not { } first || ReferenceEquals(first, args.Element)) return;
        args.Handled = true;
        PressButton(first);
    }

    /// <summary>
    /// Ctrl+Shift+Z brings typing back in a focused text field, as Windows' own Ctrl+Y does there.
    /// The field keeps the key even with nothing to bring back, so a menu's Redo doesn't get it.
    /// </summary>
    private static void RedoWithShift(Control field) => field.PreviewKeyDown += (_, e) =>
    {
        static bool Down(VirtualKey key) =>
            Microsoft.UI.Input.InputKeyboardSource.GetKeyStateForCurrentThread(key).HasFlag(Windows.UI.Core.CoreVirtualKeyStates.Down);
        if (e.Key != VirtualKey.Z || e.OriginalSource is not TextBox box) return;
        if (!Down(VirtualKey.Control) || !Down(VirtualKey.Shift) || Down(VirtualKey.Menu)) return;
        if (box.CanRedo) box.Redo();
        e.Handled = true;
    };

    /// <summary>Text with SwiftUI's line ends; a text box ends its lines with a carriage return.</summary>
    // The text each field and Swift last agreed on: what the field reported, or was given.
    private readonly System.Runtime.CompilerServices.ConditionalWeakTable<Control, string> _agreedText = new();
    /// <summary>Fields that wait for the second half of a character, and how long.</summary>
    private readonly System.Runtime.CompilerServices.ConditionalWeakTable<Control, Microsoft.UI.Dispatching.DispatcherQueueTimer> _halfText = new();

    /// <summary>Reports the text of an input at once: TextChanged for the last keys may still be to come.</summary>
    private readonly System.Runtime.CompilerServices.ConditionalWeakTable<Control, Action> _reportsNow = new();

    /// <summary>Tells Swift what was typed, unless it is the text Swift gave the field itself.</summary>
    private void ReportText(ulong handle, Control field, string text)
    {
        if (_halfText.TryGetValue(field, out var waiting)) waiting.Stop();
        _halfText.Remove(field);
        // Some keyboards and tools type an emoji as two keys. Swift can't have the first half alone, and would give back
        // another character in its place. If the second one doesn't come, the first goes.
        if (WithoutHalfCharacters(text) is var whole && whole != text)
        {
            var timer = field.DispatcherQueue.CreateTimer();
            timer.Interval = TimeSpan.FromMilliseconds(500);
            timer.IsRepeating = false;
            timer.Tick += (_, _) =>
            {
                if (!field.IsLoaded) return;
                if (field is TextBox box)
                {
                    var end = WithoutHalfCharacters(box.Text[..box.SelectionStart]).Length;
                    box.Text = WithoutHalfCharacters(box.Text);
                    box.SelectionStart = end;
                }
                else if (field is PasswordBox password) password.Password = whole;
                ReportText(handle, field, whole);
            };
            _halfText.Add(field, timer);
            timer.Start();
            return;
        }
        if (_isApplyingProperties || (_agreedText.TryGetValue(field, out var agreed) && agreed == text)) return;
        _agreedText.AddOrUpdate(field, text);
        _events.SendTextChanged(handle, text);
    }

    /// <summary>
    /// The text to put in a field, or null to leave it alone. WinUI reports typing a moment after
    /// the field shows it, so a field that differs from an unchanged Swift value holds typing Swift
    /// has yet to hear about, which an update must not undo.
    /// </summary>
    private string? TextToShow(Control field, string shown, string? wanted)
    {
        wanted ??= string.Empty;
        if (WithNewlines(wanted) == shown)
        {
            _agreedText.AddOrUpdate(field, shown);
            return null;
        }
        if (_agreedText.TryGetValue(field, out var agreed) && agreed == WithNewlines(wanted)) return null;
        _agreedText.AddOrUpdate(field, WithNewlines(wanted));
        return wanted;
    }

    private static string WithoutHalfCharacters(string text)
    {
        if (!text.Any(char.IsSurrogate)) return text;
        var whole = new System.Text.StringBuilder(text.Length);
        for (var i = 0; i < text.Length; i++)
        {
            if (!char.IsSurrogate(text[i])) whole.Append(text[i]);
            else if (char.IsSurrogatePair(text, i)) whole.Append(text[i]).Append(text[++i]);
        }
        return whole.ToString();
    }

    /// <summary>The text field in a control's template.</summary>
    private static TextBox? FieldIn(DependencyObject control)
    {
        for (var i = 0; i < Microsoft.UI.Xaml.Media.VisualTreeHelper.GetChildrenCount(control); i++)
        {
            var child = Microsoft.UI.Xaml.Media.VisualTreeHelper.GetChild(control, i);
            if ((child as TextBox ?? FieldIn(child)) is { } field) return field;
        }
        return null;
    }

    private static string WithNewlines(string text) => text.Replace("\r\n", "\n").Replace('\r', '\n');
}
