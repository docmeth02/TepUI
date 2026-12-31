# What windows_driver.py asks of UI Automation, as Narrator does. Reads a command in JSON from each line, and answers with one.
param([Parameter(Mandatory)][int]$AppId)
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, System.Drawing
Add-Type -Namespace TepUITest -Name Native -MemberDefinition @'
[StructLayout(LayoutKind.Sequential)] public struct Point { public int X, Y; }
[StructLayout(LayoutKind.Sequential)] public struct Rect { public int Left, Top, Right, Bottom; }
[DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr context);
[DllImport("user32.dll")] public static extern IntPtr WindowFromPoint(Point at);
[DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr window, out int process);
[DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
[DllImport("user32.dll")] public static extern void mouse_event(uint flags, int x, int y, int data, IntPtr extra);
[DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr window, IntPtr context, uint flags);
[DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr window, out Rect place);
'@
$null = [TepUITest.Native]::SetProcessDpiAwarenessContext(-4)
[Console]::InputEncoding = [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)

$element = [Windows.Automation.AutomationElement]
$patterns = @{
    Invoke = [Windows.Automation.InvokePattern]; Toggle = [Windows.Automation.TogglePattern]; Select = [Windows.Automation.SelectionItemPattern]
    Expand = [Windows.Automation.ExpandCollapsePattern]; Value = [Windows.Automation.ValuePattern]; Range = [Windows.Automation.RangeValuePattern]
}
$cache = [Windows.Automation.CacheRequest]::new()
$cache.TreeScope = "Subtree"
$cache.TreeFilter = [Windows.Automation.Automation]::ControlViewCondition
foreach ($property in $element::NameProperty, $element::ControlTypeProperty, $element::IsOffscreenProperty, $element::IsEnabledProperty) { $cache.Add($property) }
foreach ($pattern in $patterns.Values) { $cache.Add($pattern::Pattern) }
$cache.Add([Windows.Automation.TogglePattern]::ToggleStateProperty)
$cache.Add([Windows.Automation.SelectionItemPattern]::IsSelectedProperty)
$ofApp = [Windows.Automation.PropertyCondition]::new($element::ProcessIdProperty, $AppId)
$found = [Collections.Generic.List[object]]::new()

function Get-Pattern($of, $name) {
    $pattern = $null
    if ($of.TryGetCachedPattern($patterns[$name]::Pattern, [ref]$pattern)) { $pattern }
}

function Add-Elements($from) {
    if (-not $from.Cached.IsOffscreen) { $found.Add($from) }
    # Windows lists what is in front first, and the driver takes the last.
    $children = @($from.CachedChildren)
    $popups = @($children | Where-Object { $_.Cached.ControlType -eq [Windows.Automation.ControlType]::Window })
    [array]::Reverse($popups)
    foreach ($child in @($children | Where-Object { $_ -notin $popups }) + $popups) { Add-Elements $child }
}

function Get-Windows { $element::RootElement.FindAll("Children", $ofApp) }

function Get-Elements {
    $found.Clear()
    foreach ($window in Get-Windows) {
        try { Add-Elements $window.GetUpdatedCache($cache) } catch [Windows.Automation.ElementNotAvailableException] {} # it has just gone
    }
    foreach ($one in $found) {
        $toggle, $choice = (Get-Pattern $one Toggle), (Get-Pattern $one Select)
        @{
            name = $one.Cached.Name; role = $one.Cached.ControlType.ProgrammaticName -replace "ControlType\."; enabled = $one.Cached.IsEnabled
            on = if ($toggle) { $toggle.Cached.ToggleState -eq "On" } elseif ($choice) { $choice.Cached.IsSelected }
            does = @($patterns.Keys | Where-Object { Get-Pattern $one $_ })
        }
    }
}

function Invoke-Element($one) {
    # A text in a row or button is pressed with it.
    for ($at = $one; $at; $at = [Windows.Automation.TreeWalker]::ControlViewWalker.GetParent($at)) {
        foreach ($does in "Invoke", "Toggle", "Select", "Expand") {
            $pattern = $null
            if ($at.TryGetCurrentPattern($patterns[$does]::Pattern, [ref]$pattern)) { $pattern.$does(); return }
        }
    }
    throw "nothing to press"
}

function Open-ContextMenu($one) {
    $place = $one.Current.BoundingRectangle
    $at = [TepUITest.Native+Point]@{ X = $place.X + $place.Width / 2; Y = $place.Y + $place.Height / 2 }
    $process = 0
    $null = [TepUITest.Native]::GetWindowThreadProcessId([TepUITest.Native]::WindowFromPoint($at), [ref]$process)
    if ($process -ne $AppId) { throw "another program's window is in front of the app's" }
    $null = [TepUITest.Native]::SetCursorPos($at.X, $at.Y)
    Start-Sleep -Milliseconds 100
    foreach ($flag in 0x8, 0x10) { [TepUITest.Native]::mouse_event($flag, 0, 0, 0, 0) }
}

function Save-Picture($path) {
    $window = @(Get-Windows)[0].Current.NativeWindowHandle
    $place = [TepUITest.Native+Rect]::new()
    $null = [TepUITest.Native]::GetWindowRect($window, [ref]$place)
    $picture = [Drawing.Bitmap]::new($place.Right - $place.Left, $place.Bottom - $place.Top)
    $graphics = [Drawing.Graphics]::FromImage($picture)
    $context = $graphics.GetHdc()
    $null = [TepUITest.Native]::PrintWindow($window, $context, 2) # with what the GPU draws
    $graphics.ReleaseHdc($context)
    $picture.Save($path)
}

while ($line = [Console]::ReadLine()) {
    $command = $line | ConvertFrom-Json
    try {
        $one = if ($null -ne $command.at) { $found[$command.at] }
        $answer = switch ($command.do) {
            "elements" { , @(Get-Elements) }
            "press" { Invoke-Element $one }
            "expand" { (Get-Pattern $one Expand).Expand() }
            "write" { $one.SetFocus(); (Get-Pattern $one Value).SetValue($command.text) }
            "hold" { Open-ContextMenu $one }
            "picture" { Save-Picture $command.path }
            "front" {
                # Only what the person does may put another window in front, and restoring one counts as that.
                $pattern = @(Get-Windows)[0].GetCurrentPattern([Windows.Automation.WindowPattern]::Pattern)
                $pattern.SetWindowVisualState("Minimized"); Start-Sleep -Milliseconds 500; $pattern.SetWindowVisualState("Normal")
            }
            "close" { @(Get-Windows)[0].GetCurrentPattern([Windows.Automation.WindowPattern]::Pattern).Close() }
        }
        [Console]::WriteLine((ConvertTo-Json @{ answer = $answer } -Compress -Depth 5))
    } catch { [Console]::WriteLine((ConvertTo-Json @{ error = "$_" } -Compress)) }
}
