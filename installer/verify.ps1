param([string]$Target, [string]$Version, [string]$Arch = 'x64')
$ErrorActionPreference = 'Stop'
$setup = (Resolve-Path "./waraqatak-windows-$Version-$Arch-setup.exe").Path
$product = 'ورقتك (Waraqatak)'
$marketing = $Version.Split('+')[0]
$file = $Version.Replace('+','.')
$key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\ElmahdiDev.Waraqatak.Windows_is1'
$runKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$links = @(
  (Join-Path ([Environment]::GetFolderPath('DesktopDirectory')) 'Waraqatak.lnk'),
  (Join-Path ([Environment]::GetFolderPath('Programs')) 'Waraqatak.lnk')
)
$exe = Join-Path $Target 'waraqatak.exe'
$identity = (Get-Item $exe).VersionInfo
if ($identity.ProductName -ne 'Waraqatak - ورقتك') { throw 'Data directory identity changed' }
$data = Join-Path $env:APPDATA 'Elmahdi Dev\Waraqatak - ورقتك'
if (Test-Path $data) { throw 'Refusing to run destructive tests with existing data' }
if ($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted') {
  throw 'Only run on a disposable GitHub-hosted runner'
}
$marker = Join-Path $data 'keep.txt'
$wsh = New-Object -ComObject WScript.Shell
function Test-Installation([bool]$Auto) {
  foreach ($name in 'waraqatak.exe','vcruntime140.dll','msvcp140.dll','flutter_windows.dll','sqlite3.dll','unins000.exe') {
    if (!(Test-Path "$Target/$name")) { throw "Missing $name" }
  }
  foreach ($link in $links) {
    if (!(Test-Path $link) -or $wsh.CreateShortcut($link).TargetPath -ne $exe) { throw 'Missing or incorrect shortcut' }
  }
  $registration = Get-ItemProperty $key
  if ($registration.DisplayName -ne $product -or $registration.DisplayVersion -ne $marketing -or
      $registration.Publisher -ne 'Elmahdi Dev' -or $registration.InstallLocation.TrimEnd('\') -ne $Target -or
      !$registration.EstimatedSize -or !$registration.HelpLink -or !$registration.URLUpdateInfo -or
      $registration.DisplayIcon -notlike '*waraqatak.exe*') { throw 'Apps and features metadata failed' }
  $value = (Get-ItemProperty -Path $runKey -ErrorAction SilentlyContinue).Waraqatak
  if (($Auto -and $value -ne "`"$exe`"") -or (!$Auto -and $value)) { throw 'Unexpected startup option' }
  foreach ($binary in $setup,$exe) {
    $info = (Get-Item $binary).VersionInfo
    Write-Host "Checking $([IO.Path]::GetFileName($binary)) file $($info.FileVersion) product $($info.ProductVersion)"
    # Inno reserves fixed-width string slots and pads them with spaces.
    if ($info.CompanyName.TrimEnd() -ne 'Elmahdi Dev' -or $info.FileVersion.TrimEnd() -ne $file -or $info.ProductVersion.TrimEnd() -ne $marketing -or
        $info.LegalCopyright.TrimEnd() -ne '(c) 2026 Elmahdi Dev' -or $info.FileDescription.TrimEnd() -ne $product) { throw "Version metadata mismatch for $binary [$($info.CompanyName), $($info.FileDescription), $($info.LegalCopyright)]"  }
  }
  python -B tool/windows_config.py directory "$Target"
  if ($LASTEXITCODE) { throw 'Installed config mismatch' }
}
function Invoke-Wizard([string]$Program,[string]$Options) {
  $proc = Start-Process $Program -ArgumentList "/VERYSILENT /SUPPRESSMSGBOXES /NORESTART $Options" -PassThru
  if (!$proc.WaitForExit(90000) -or $proc.ExitCode -ne 0) { throw 'Silent installer operation failed' }
}
function Remove-TestInstallation([bool]$Erase) {
  $options = if ($Erase) { '/REMOVEUSERDATA=1 /CONFIRMREMOVEUSERDATA=1' } else { '' }
  Invoke-Wizard "$Target/unins000.exe" $options
  for ($j=0; $j -lt 30 -and (Test-Path $Target); $j++) { Start-Sleep -Milliseconds 500 }
  if ((Test-Path $Target) -or (Test-Path $key)) { throw 'Install directory or registration left behind' }
  foreach ($link in $links) { if (Test-Path $link) { throw 'Shortcut left behind' } }
  if ((Get-ItemProperty -Path $runKey -ErrorAction SilentlyContinue).Waraqatak) { throw 'Startup value left behind' }
  if ($Erase) {
    # The data tree is removed at usPostUninstall, after the program folder,
    # by the uninstaller copy running from a temp folder: wait for it too.
    for ($j=0; $j -lt 40 -and (Test-Path $data); $j++) { Start-Sleep -Milliseconds 500 }
    if (Test-Path $data) { throw 'Explicit cleanup failed' }
  } elseif ((Get-Content $marker) -ne 'preserve') { throw 'User data lost' }
}
Write-Host 'Validating fresh installation'
Test-Installation $false
New-Item -ItemType Directory $data | Out-Null
Set-Content $marker 'preserve'
# Exercise the installed binary without contacting the production service.
$config = Join-Path $Target 'data/flutter_assets/assets/elmahdi-services.json'
$offline = Join-Path $env:RUNNER_TEMP 'installed-config.json'
Move-Item -LiteralPath $config -Destination $offline
try {
  Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class CloseSmoke {
  [DllImport("user32.dll", EntryPoint = "PostMessageW")]
  public static extern bool PostMessage(IntPtr window, uint msg, UIntPtr w, IntPtr l);
}
'@
  foreach ($cycle in 1..3) {
    $app = Start-Process $exe -PassThru
    try {
      for ($i=0; $i -lt 450; $i++) {
        Start-Sleep -Milliseconds 100
        $app.Refresh()
        if ($app.HasExited) { throw "Unexpected exit at startup, cycle $cycle" }
        if ($app.MainWindowHandle -and $app.Responding) { break }
      }
      if (!$app.MainWindowHandle -or !$app.Responding) { throw 'Installed window not responsive' }
      Start-Sleep -Seconds 3
      # WM_SYSCOMMAND / SC_CLOSE (caption X and Alt+F4), then WM_CLOSE.
      $sent = if ($cycle -eq 2) { $app.CloseMainWindow() } else {
        [CloseSmoke]::PostMessage($app.MainWindowHandle, 0x0112, [UIntPtr]0xF060, [IntPtr]::Zero)
      }
      if (!$sent -or !$app.WaitForExit(15000) -or $app.ExitCode -ne 0) {
        throw "Installed app failed to close normally, cycle $cycle"
      }
      Write-Host "Installed startup and graceful close passed, cycle $cycle"
    } finally { $app.Dispose() }
  }
} finally { Move-Item -LiteralPath $offline -Destination $config }
if (!(Test-Path "$data/warqatek_free.db")) { throw 'Installed app did not initialize SQLite' }
Write-Host 'Validating English upgrade'
Invoke-Wizard $setup '/LANG=en'
Test-Installation $false
if ((Get-Content $marker) -ne 'preserve') { throw 'Upgrade lost data' }
Write-Host 'Validating default retention'
Remove-TestInstallation $false
Write-Host 'Validating Arabic installation with automatic login startup'
Invoke-Wizard $setup "/LANG=ar /DIR=`"$Target`" /TASKS=desktop,startmenu,autostart"
Test-Installation $true
Invoke-Wizard $setup '/LANG=ar'
Test-Installation $true
if ((Get-Content $marker) -ne 'preserve') { throw 'Reinstall lost data' }
Write-Host 'Validating expressly confirmed data removal'
Remove-TestInstallation $true
Write-Host 'Verified installation, upgrade, task persistence and both uninstall modes'
