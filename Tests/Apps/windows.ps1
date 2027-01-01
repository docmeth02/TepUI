# Builds each of the apps here and uses it: windows.ps1 <folder with a short path> <folder for pictures>
param([Parameter(Mandatory)][string]$Work, [Parameter(Mandatory)][string]$Pictures)
$ErrorActionPreference = "Stop"
$PSNativeCommandUseErrorActionPreference = $true
$repo = (Resolve-Path "$PSScriptRoot/../..").Path
$app, $launcher = "$Work\SmallApp", "$Work\launcher"
New-Item -ItemType Directory -Force $Work, $Pictures | Out-Null
dotnet build "$repo/Sources/TepWinUI/WinUIHost/TepWinUI.Launcher/TepWinUI.Launcher.csproj" -c Release -p:Platform=x64 -o $launcher

$failed = @()
foreach ($name in "Fieldbook", "Errands", "Budget") {
    # Git's, as the one of Windows is for Linux.
    & "$env:ProgramFiles\Git\bin\bash.exe" "$PSScriptRoot/make.sh" $name ($app -replace "\\", "/")
    swift build --package-path $app --product SmallAppBridge
    $products = (swift build --package-path $app --show-bin-path).Trim()
    @{ appName = "Small App"; windowTitle = "Small App"; dllName = "$products\SmallAppBridge.dll"; entrySymbol = "tepui_app_create_winui_session" } |
        ConvertTo-Json | Set-Content "$launcher\tepui-app.json"
    try { python "$PSScriptRoot/use.py" windows $name "$launcher\TepWinUI.Launcher.exe" --out "$Pictures\$name" } catch { $failed += $name }
}
if ($failed) { throw "failed: $($failed -join ', ')" }
