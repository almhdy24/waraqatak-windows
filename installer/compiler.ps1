$ErrorActionPreference = 'Stop'
$root = "${env:ProgramFiles(x86)}\Inno Setup 6"
function Test-PinnedCompiler {
  if (!(Test-Path "$root/ISCC.exe")) { return $false }
  $info = (Get-Item "$root/ISCC.exe").VersionInfo
  return ("$($info.FileMajorPart).$($info.FileMinorPart).$($info.FileBuildPart)" -eq '6.7.1')
}
if (!(Test-PinnedCompiler)) {
  $setup = Join-Path $env:RUNNER_TEMP 'innosetup-6.7.1.exe'
  Invoke-WebRequest 'https://github.com/jrsoftware/issrc/releases/download/is-6_7_1/innosetup-6.7.1.exe' -OutFile $setup
  if ((Get-FileHash $setup).Hash -ne '4d11e8050b6185e0d49bd9e8cc661a7a59f44959a621d31d11033124c4e8a7b0') {
    throw 'Unexpected Inno Setup compiler download'
  }
  $root = Join-Path $env:RUNNER_TEMP 'PinnedInno'
  $install = Start-Process $setup -ArgumentList "/CURRENTUSER /VERYSILENT /SUPPRESSMSGBOXES /NORESTART /DIR=`"$root`"" -Wait -PassThru
  if ($install.ExitCode -ne 0 -or !(Test-PinnedCompiler)) { throw 'Compiler pin failed' }
}
if ((Get-FileHash installer/languages/Arabic.isl).Hash -ne 'd621121eba68640cc9cb3e1e63593d9b5905c15ab6d1dcfa168df603f52e0cad') {
  throw 'Translation differs from pinned Inno Setup source'
}
"ISCC_PATH=$root\ISCC.exe" >> $env:GITHUB_ENV
