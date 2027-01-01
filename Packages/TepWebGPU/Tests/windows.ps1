# Tests the package, and opens its demo: windows.ps1 <folder with a short path>. Tests/Apps/windows.ps1 has built the launcher there.
param([Parameter(Mandatory)][string]$Work)
$ErrorActionPreference = "Stop"
$PSNativeCommandUseErrorActionPreference = $true
$package = (Resolve-Path "$PSScriptRoot/..").Path
Push-Location $package
try {
    & "$env:ProgramFiles\Git\bin\bash.exe" ./setup.sh windows-x86_64
    swift test --scratch-path "$Work\gpu" --skip window
    swift build --package-path Demo --scratch-path "$Work\gpudemo" --product GPUDemoBridge
    $products = (swift build --package-path Demo --scratch-path "$Work\gpudemo" --show-bin-path).Trim()
} finally { Pop-Location }
@{ appName = "GPU Demo"; windowTitle = "GPU Demo"; dllName = "$products\GPUDemoBridge.dll"; entrySymbol = "tepui_app_create_winui_session" } |
    ConvertTo-Json | Set-Content "$Work\launcher\tepui-app.json"
python "$PSScriptRoot/windows_test.py" "$Work\launcher\TepWinUI.Launcher.exe"
