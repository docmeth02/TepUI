# Makes a new app and its installer, installs it, opens it without Swift on the PATH, and removes it again.
# Needs Swift, the .NET SDK and NSIS, and the rights of an administrator.
#
#   Tests/WindowsPackages/test.ps1 <empty folder with a short path>
param([Parameter(Mandatory)][string]$Work)
$ErrorActionPreference = "Stop"
$PSNativeCommandUseErrorActionPreference = $true
$repo = (Resolve-Path "$PSScriptRoot/../..").Path
$name = "Packaged App"
New-Item -ItemType Directory -Force $Work | Out-Null
$env:PATH += ";${env:ProgramFiles(x86)}\NSIS"

Push-Location $repo
swift build --product tepui --scratch-path "$Work\tool"
$tools = (swift build --scratch-path "$Work\tool" --show-bin-path).Trim()
$tepui = "$tools\tepui.exe"
& $tepui init $name --dir "$Work\app" --tepui-path $repo
Pop-Location
Push-Location "$Work\app"
& $tepui package --target windows --format nsis --app-name $name --version 1.2.3
$setup = Get-Item "dist\*-Setup.exe"
Pop-Location
"ok    the installer has $([math]::Round($setup.Length / 1MB)) MB"

Start-Process $setup.FullName -ArgumentList "/S" -Wait
$key = "HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\$name"
$entry = Get-ItemProperty $key
if ($entry.DisplayVersion -ne "1.2.3") { throw "the installed version is $($entry.DisplayVersion)" }
$folder = $entry.InstallLocation
"ok    it is installed in $folder"

# What the app needs has to be in its folder or in Windows.
$path = $env:PATH
$env:PATH = "$env:SystemRoot\System32;$env:SystemRoot"
$app = Start-Process $entry.DisplayIcon -PassThru
$env:PATH = $path
for ($i = 0; $i -lt 60 -and -not $app.HasExited -and $app.MainWindowHandle -eq 0; $i++) { Start-Sleep 1; $app.Refresh() }
if ($app.HasExited) { throw "the app ended with $($app.ExitCode)" }
if ($app.MainWindowHandle -eq 0) { throw "the app shows no window" }
Start-Sleep 3
Add-Type -AssemblyName System.Drawing, System.Windows.Forms
$screen = [Windows.Forms.Screen]::PrimaryScreen.Bounds
$picture = [Drawing.Bitmap]::new($screen.Width, $screen.Height)
[Drawing.Graphics]::FromImage($picture).CopyFromScreen(0, 0, 0, 0, $picture.Size)
$picture.Save("$Work\installed.png")
$app.Refresh()
$title = $app.MainWindowTitle
$outside = $app.Modules.FileName | Where-Object { -not $_.StartsWith($folder, "OrdinalIgnoreCase") -and -not $_.StartsWith($env:SystemRoot, "OrdinalIgnoreCase") }
if ($outside) { throw "it uses libraries from elsewhere: $outside" }
$app.CloseMainWindow() | Out-Null
if (-not $app.WaitForExit(30000)) { $app.Kill(); throw "the app doesn't end when its window is closed" }
"ok    it opens '$title' and ends with its window"

# The uninstaller goes on in a copy of itself, so waiting for it isn't enough.
Start-Process "$folder\Uninstall.exe" -ArgumentList "/S" -Wait
for ($i = 0; $i -lt 30 -and (Test-Path $folder); $i++) { Start-Sleep 1 }
if ((Test-Path $folder) -or (Test-Path $key)) { throw "something is left after it was removed" }
"ok    it is removed"
