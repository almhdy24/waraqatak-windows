# Run with PowerShell 7 on Windows. Only GDI+ and the app's own assets are used.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
Set-Location "$PSScriptRoot/.."
$dest = New-Item -Force -ItemType Directory build/installer-art
$ico = 'windows/runner/resources/app_icon.ico'
$bytes = [IO.File]::ReadAllBytes((Resolve-Path $ico))
$logo = $null
$sizes = @()
for ($i=0; $i -lt [BitConverter]::ToUInt16($bytes,4); $i++) {
  $entry = 6 + 16*$i
  $offset = [BitConverter]::ToInt32($bytes,$entry+12)
  $len = [BitConverter]::ToInt32($bytes,$entry+8)
  $stream = [IO.MemoryStream]::new($bytes,$offset,$len,$false)
  $frame = [Drawing.Bitmap]::new($stream)
  $sizes += $frame.Width
  if ($frame.Width -ne $frame.Height -or $frame.GetPixel(0,0).A -eq 255) { throw 'Expected transparent square icon' }
  if ($frame.Width -eq 256) { $logo = [Drawing.Bitmap]::new($frame) }
  $frame.Dispose()
  $stream.Dispose()
}
foreach ($size in 16,24,32,48,64,128,256) {
  if ($size -notin $sizes) { throw 'Missing application icon size' }
}
$logo.Save("$dest/logo.png",[Drawing.Imaging.ImageFormat]::Png)
Copy-Item $ico "$dest/app_icon.ico"
function New-Color([string]$hex) { [Drawing.ColorTranslator]::FromHtml($hex) }
function Draw-Label($canvas,$label,$pixels,$y,$color,$weight) {
  $font = [Drawing.Font]::new('Segoe UI',$pixels,$weight,[Drawing.GraphicsUnit]::Pixel)
  $brush = [Drawing.SolidBrush]::new((New-Color $color))
  $align = [Drawing.StringFormat]::new()
  $align.Alignment = [Drawing.StringAlignment]::Center
  $canvas.DrawString($label,$font,$brush,[Drawing.PointF]::new(101,$y),$align)
  $align.Dispose()
  $brush.Dispose()
  $font.Dispose()
}
function Save-Art($w,$h,$name,$small) {
  $image = [Drawing.Bitmap]::new($w,$h)
  $g = [Drawing.Graphics]::FromImage($image)
  $g.SmoothingMode = 'AntiAlias'
  $g.InterpolationMode = 'HighQualityBicubic'
  $g.TextRenderingHint = 'AntiAliasGridFit'
  if ($small) {
    $g.DrawImage($logo, [Drawing.Rectangle]::new(0,0,$w,$h))
  } else {
    $g.ScaleTransform(($w/202.0),($h/386.0))
    $fill = [Drawing.Drawing2D.LinearGradientBrush]::new([Drawing.Point]::new(0,0),[Drawing.Point]::new(206,390),(New-Color '#155E63'),(New-Color '#092F35'))
    $g.FillRectangle($fill,0,0,202,386)
    $line = [Drawing.Pen]::new([Drawing.Color]::FromArgb(52,111,195,184),0.8)
    foreach ($r in 42,56,70,84,98,112,126,140) {
      $g.DrawEllipse($line,(-4-$r),(-25-$r),(2*$r),(2*$r))
      $g.DrawEllipse($line,(218-$r),(426-$r),(2*$r),(2*$r))
    }
    $g.FillEllipse([Drawing.Brushes]::White,56,65,90,90)
    $g.DrawImage($logo,[Drawing.Rectangle]::new(69,78,64,64))
    Draw-Label $g 'ورقتك' 32 165 '#FFFFFF' 'Bold'
    Draw-Label $g 'Waraqatak' 18 211 '#BDEDE5' 'Bold'
    Draw-Label $g 'ورقتك جاهزة' 15 252 '#FFFFFF' 'Regular'
    Draw-Label $g 'Your documents, ready' 11 278 '#D5F2ED' 'Regular'
    Draw-Label $g 'Elmahdi Dev' 11 348 '#A2E0D6' 'Bold'
    $fill.Dispose()
    $line.Dispose()
  }
  $image.Save("$dest/$name.png",[Drawing.Imaging.ImageFormat]::Png)
  $g.Dispose()
  $image.Dispose()
}
foreach ($d in @(@(100,202,386,58),@(125,269,515,77),@(150,336,643,97),@(175,403,772,116),@(200,430,824,124),@(225,498,953,143),@(250,534,1022,159))) {
  Save-Art $d[1] $d[2] "side-$($d[0])" $false
  Save-Art $d[3] $d[3] "header-$($d[0])" $true
}
$logo.Dispose()
