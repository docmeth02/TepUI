# Builds TepUI's launcher for apps that are packaged on Linux or a Mac (tepui package --host-pack).
# Needs the .NET SDK, on Windows.
#
#   Packaging/windows/host-pack.ps1 <x64|ARM64> <version of TepUI> <file.zip>
param([Parameter(Mandatory)][string]$Platform, [Parameter(Mandatory)][string]$Version, [Parameter(Mandatory)][string]$Zip)
$ErrorActionPreference = "Stop"
$PSNativeCommandUseErrorActionPreference = $true
$repo = (Resolve-Path "$PSScriptRoot/../..").Path
$rid = "win-$($Platform.ToLower())"
$out = Join-Path ([IO.Path]::GetTempPath()) "tepui-host-$rid"
if (Test-Path $out) { Remove-Item -Recurse -Force $out }

dotnet publish "$repo/Sources/TepWinUI/WinUIHost/TepWinUI.Launcher/TepWinUI.Launcher.csproj" -c Release -r $rid --self-contained true -p:Platform=$Platform -o $out
@{ schemaVersion = 1; version = $Version; rid = $rid; platform = $Platform; launcherExecutable = "TepWinUI.Launcher.exe" } |
    ConvertTo-Json | Set-Content -Path "$out/tepui-host-pack.json" -Encoding utf8NoBOM
New-Item -ItemType Directory -Force (Split-Path -Parent ([IO.Path]::GetFullPath($Zip))) | Out-Null
Compress-Archive -Path "$out/*" -DestinationPath $Zip -Force
Get-FileHash $Zip -Algorithm SHA256
