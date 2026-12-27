# Makes the all-in-one zip: the app (with the MemeBoard Converter built in) and all the addons.
#   dev/package.ps1 -App <folder with MilkSuiteLog.exe> [-Out <folder>]
param([Parameter(Mandatory = $true)][string]$App, [string]$Out = "out")
$ErrorActionPreference = "Stop"
$repo = Split-Path -Parent $PSScriptRoot
$toc = Get-Content (Join-Path $repo "addons/MilkSuite/MilkSuite.toc")
$version = (($toc | Where-Object { $_ -match '^## Version:' }) -replace '^## Version:\s*', '').Trim()

# The app, the core and every part share one version number.
$exe = Join-Path $App "MilkSuiteLog.exe"
$info = (Get-Item $exe).VersionInfo
$appVersion = "$($info.FileMajorPart).$($info.FileMinorPart).$($info.FileBuildPart)"
if ($appVersion -ne $version) { throw "The app is $appVersion but the addons are $version. Give them the same version." }
$parts = @("MilkSuite") + ((($toc | Where-Object { $_ -match '^## X-MilkSuite-Parts:' }) -replace '^[^:]+:', '') -split ',' | ForEach-Object { $_.Trim() })
foreach ($p in $parts) {
    if (-not (Select-String -Path (Join-Path $repo "addons/$p/$p.toc") -Pattern "^## Version:\s*$([regex]::Escape($version))\s*$" -Quiet)) { throw "$p isn't version $version." }
}
if (-not (Select-String -Path (Join-Path $repo "app/src/MainForm.cs") -SimpleMatch "AppVersion = `"$version`"" -Quiet)) { throw "AppVersion in MainForm.cs isn't $version." }

$root = "MilkSuite App and Addons"
New-Item -ItemType Directory -Force $Out | Out-Null
$zip = Join-Path (Resolve-Path $Out).Path "MilkSuite-$version.zip"
if (Test-Path $zip) { Remove-Item $zip }
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$z = [IO.Compression.ZipFile]::Open($zip, "Create")
function Add-File($from, $name) { [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($z, $from, "$root/$name", "Optimal") }
try {
    Add-File (Resolve-Path $exe).Path "MilkSuiteLog.exe"
    $config = "$exe.config"
    if (Test-Path $config) { Add-File (Resolve-Path $config).Path "MilkSuiteLog.exe.config" }
    Add-File (Join-Path $repo "app/START HERE.txt") "START HERE.txt"
    Add-File (Join-Path $repo "app/README.txt") "README.txt"
    foreach ($p in $parts) {
        $dir = (Resolve-Path (Join-Path $repo "addons/$p")).Path
        Get-ChildItem $dir -Recurse -File | ForEach-Object { Add-File $_.FullName ("AddOns/$p" + $_.FullName.Substring($dir.Length).Replace("\", "/")) }
    }
    # separate addons that come in the same zip (copied into AddOns by hand; the app installs only MilkSuite's parts)
    foreach ($extra in @("MilkTable")) {
        $dir = (Resolve-Path (Join-Path $repo "extras/$extra")).Path
        Get-ChildItem $dir -Recurse -File | ForEach-Object { Add-File $_.FullName ("AddOns/$extra" + $_.FullName.Substring($dir.Length).Replace("\", "/")) }
    }
} finally { $z.Dispose() }
"Made MilkSuite-$version.zip: the app and $($parts.Count) addon folders, $((Get-Item $zip).Length) bytes"
