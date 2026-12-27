# Disposable CI desktop only. Capture the wizard, never the whole desktop.
param([Parameter(Mandatory)][ValidateSet('x64','arm64')][string]$Arch)
$ErrorActionPreference = 'Stop'
if ($env:GITHUB_ACTIONS -ne 'true') { exit 0 }
Add-Type -AssemblyName System.Drawing
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public class WizardShot {
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr hwnd, IntPtr dc, uint flags);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hwnd, out Rect rect);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr hwnd, uint msg, IntPtr w, IntPtr l);
  public struct Rect { public int Left, Top, Right, Bottom; }
}
'@
$folder = New-Item -ItemType Directory -Force build/wizard-preview
foreach ($language in 'ar','en') {
  $launcher = Start-Process "./waraqatak-windows-$env:VERSION-$Arch-setup.exe" -ArgumentList "/SP- /LANG=$language" -PassThru
  try {
    $window = [IntPtr]::Zero
    for ($i=0; $i -lt 20; $i++) {
      Start-Sleep -Milliseconds 450
      $child = Get-CimInstance Win32_Process -Filter "ParentProcessId=$($launcher.Id)" | Select-Object -First 1
      if ($child) {
        $window = (Get-Process -Id $child.ProcessId).MainWindowHandle
        if ($window -ne [IntPtr]::Zero) { break }
      }
    }
    if ($window -eq [IntPtr]::Zero) { continue }
    foreach ($page in 1,2) {
      Start-Sleep -Milliseconds 850
      $rect = New-Object WizardShot+Rect
      if (![WizardShot]::GetWindowRect($window,[ref]$rect)) { break }
      $image = [Drawing.Bitmap]::new(($rect.Right-$rect.Left),($rect.Bottom-$rect.Top))
      $graphics = [Drawing.Graphics]::FromImage($image)
      $dc = $graphics.GetHdc()
      $ok = [WizardShot]::PrintWindow($window,$dc,2)
      $graphics.ReleaseHdc($dc)
      if ($ok) { $image.Save("$folder/$language-$page.png",[Drawing.Imaging.ImageFormat]::Png) }
      $graphics.Dispose()
      $image.Dispose()
      if ($page -eq 1) {
        # One Next command at most, well before Ready.
        [void][WizardShot]::PostMessage($window,0x111,[IntPtr]1,[IntPtr]::Zero)
      }
    }
  } finally {
    if (!$launcher.HasExited) { $launcher.Kill($true); $launcher.WaitForExit(5000) | Out-Null }
  }
}
