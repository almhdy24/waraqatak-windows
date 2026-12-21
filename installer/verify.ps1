param([string]$Target, [string]$Version)
$ErrorActionPreference = 'Stop'
$setup = (Resolve-Path "./waraqatak-windows-$Version-setup.exe").Path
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
  $value = Get-ItemPropertyValue -Path $runKey -Name Waraqatak -ErrorAction SilentlyContinue
  if (($Auto -and $value -ne "`"$exe`"") -or (!$Auto -and $value)) { throw 'Unexpected startup option' }
  foreach ($binary in $setup,$exe) {
    $info = (Get-Item $binary).VersionInfo
    if ($info.CompanyName -ne 'Elmahdi Dev' -or $info.FileVersion -ne $file -or $info.ProductVersion -ne $marketing -or
        $info.LegalCopyright -ne '(c) 2026 Elmahdi Dev' -or $info.FileDescription -ne $product) { throw 'Version metadata mismatch' }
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
  if (Get-ItemPropertyValue $runKey -Name Waraqatak -ErrorAction SilentlyContinue) { throw 'Startup value left behind' }
  if ($Erase) {
    if (Test-Path $data) { throw 'Explicit cleanup failed' }
  } elseif ((Get-Content $marker) -ne 'preserve') { throw 'User data lost' }
}
Test-Installation $false
New-Item -ItemType Directory $data | Out-Null
Set-Content $marker 'preserve'
Invoke-Wizard $setup '/LANG=en'
Test-Installation $false
if ((Get-Content $marker) -ne 'preserve') { throw 'Upgrade lost data' }
Remove-TestInstallation $false
Invoke-Wizard $setup "/LANG=ar /DIR=`"$Target`" /TASKS=desktop,startmenu,autostart"
Test-Installation $true
Invoke-Wizard $setup '/LANG=ar'
Test-Installation $true
if ((Get-Content $marker) -ne 'preserve') { throw 'Reinstall lost data' }
Remove-TestInstallation $true
Write-Host 'Verified installation, upgrade, task persistence and both uninstall modes'
