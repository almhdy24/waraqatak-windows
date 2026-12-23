// Host side of the website screenshots on Windows. Runs on the windows-latest
// runner, opens the demo shop database seeded on the Android emulator, checks
// the Windows app's totals, then captures the app window itself (PrintWindow)
// at 1366x768 and 1920x1080. If the window cannot be captured at a size, the
// Flutter render of the running app at that size is saved instead and the
// manifest says so.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_driver/flutter_driver.dart';

const outDir = 'build/site_shots';

const captureScript = r'''
param([string]$Out, [int]$W, [int]$H)
Add-Type -AssemblyName System.Drawing
Add-Type -TypeDefinition @"
using System; using System.Runtime.InteropServices;
public class WinCap {
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr dc, uint f);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr a, int x, int y, int cx, int cy, uint f);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
  public struct RECT { public int L, T, R, B; }
}
"@
$p = Get-Process | Where-Object { $_.MainWindowTitle -like '*Waraqatak*' } | Select-Object -First 1
if (!$p) { Write-Output 'NOWINDOW'; exit 2 }
$h = $p.MainWindowHandle
if ($W -gt 0) { [WinCap]::ShowWindow($h, 9) | Out-Null; Start-Sleep -Milliseconds 500; [WinCap]::SetWindowPos($h, [IntPtr]::Zero, 0, 0, $W, $H, 0x0040) | Out-Null; Start-Sleep -Milliseconds 1500 }
[WinCap]::SetForegroundWindow($h) | Out-Null
$r = New-Object 'WinCap+RECT'; [WinCap]::GetWindowRect($h, [ref]$r) | Out-Null
$bw = $r.R - $r.L; $bh = $r.B - $r.T
$b = New-Object Drawing.Bitmap $bw, $bh
$g = [Drawing.Graphics]::FromImage($b); $dc = $g.GetHdc()
$ok = [WinCap]::PrintWindow($h, $dc, 2); $g.ReleaseHdc($dc); $g.Dispose()
if ($ok) { $b.Save($Out, [Drawing.Imaging.ImageFormat]::Png) }
$b.Dispose()
Write-Output "$bw x $bh ok=$ok"
''';

Future<void> main() async {
  Directory(outDir).createSync(recursive: true);
  final ps1 = File('$outDir/capture.ps1')..writeAsStringSync(captureScript);
  final log = StringBuffer();
  void note(String s) { stdout.writeln(s); log.writeln(s); }
  void saveLog() => File('$outDir/run-log.txt').writeAsStringSync(log.toString());

  final shopText = File('tool/site_screenshots/shop.json').readAsStringSync();
  final expText = File('tool/site_screenshots/expected.json').readAsStringSync();
  final dbFile = Directory('tool/site_screenshots').listSync().whereType<File>().firstWhere((f) => f.path.endsWith('.db'));
  final ids = (jsonDecode(File('tool/site_screenshots/ids.json').readAsStringSync()) as Map)['ids'];
  final shop = jsonDecode(shopText) as Map<String, dynamic>;
  final anchor = (shop['clock'] as Map)['anchor'] as String;

  final driver = await FlutterDriver.connect(printCommunication: false);
  Future<String> req(String m) async {
    final r = await driver.requestData(m, timeout: const Duration(minutes: 10));
    final label = m.length > 40 ? '${m.substring(0, 40)}…' : m;
    final first = r.split('\n').first;
    note('$label -> ${first.length > 300 ? '${first.substring(0, 300)}…' : first}');
    if (r.startsWith('error')) { note(r); saveLog(); throw StateError('app error for "$label"'); }
    return r;
  }

  final manifest = <Map<String, Object?>>[];
  Future<void> cap(String name) async {
    for (final (w, h) in [(1366, 768), (1920, 1080)]) {
      final file = '$outDir/$name-${w}x$h.png';
      final r = await Process.run('powershell', ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ps1.path, '-Out', file, '-W', '$w', '-H', '$h']);
      final out = '${r.stdout}'.trim();
      var how = 'window (PrintWindow)';
      if (r.exitCode != 0 || !File(file).existsSync() || !out.startsWith('$w x $h')) {
        // The runner could not give the window this size: keep what the window gave,
        // and also save Flutter's own render of the running app.
        if (File(file).existsSync()) File(file).renameSync(file.replaceFirst('.png', '-window.png'));
        File(file).writeAsBytesSync(await driver.screenshot());
        how = 'flutter render (window capture gave: $out)';
      }
      manifest.add({'screen': name, 'file': file.split('/').last, 'size': '${w}x$h', 'capture': how});
      note('captured $name ${w}x$h via $how');
    }
  }

  var ok = false;
  final realStart = DateTime.now();
  final sw = Stopwatch()..start();
  try {
    // Fixed clock: the demo day, 10:00 (two days back at most; restored at the end).
    final set = await Process.run('powershell', ['-NoProfile', '-Command', "Set-Date -Date '$anchor 10:00:00' | Out-Null; Get-Date -Format o"]);
    note('clock: ${'${set.stdout}'.trim()}');

    await req('load:$shopText');
    await req('expected:$expText');
    final dbName = dbFile.uri.pathSegments.last;
    await req('empty:$dbName');
    await req('show:first_run');
    await cap('first_run');

    await req('restoredb:${jsonEncode({'name': dbName, 'base64': base64Encode(dbFile.readAsBytesSync()), 'ids': ids})}');
    final verify = jsonDecode(await req('verify')) as Map<String, dynamic>;
    File('$outDir/verify.json').writeAsStringSync(const JsonEncoder.withIndent(' ').convert(verify));
    final mismatches = (verify['mismatches'] as List).cast<String>();
    if (mismatches.isNotEmpty) {
      note('STOP: the Windows app totals disagree with the demo data:');
      mismatches.forEach(note);
      exitCode = 3;
      return;
    }
    for (final s in ['home', 'shell_documents', 'shell_customers', 'shell_products', 'shell_settings', 'quick_sale', 'invoice_new', 'invoice', 'invoice_print', 'stock', 'customer', 'report_center', 'trial_balance', 'sales_by_item', 'aging', 'sales_report', 'income', 'sync', 'sync_diagnostics']) {
      await req('show:$s');
      await cap(s);
    }
    ok = true;
  } finally {
    File('$outDir/captures.json').writeAsStringSync(const JsonEncoder.withIndent(' ').convert(manifest));
    final now = realStart.add(sw.elapsed);
    await Process.run('powershell', ['-NoProfile', '-Command', "Set-Date -Date '${now.toIso8601String()}' | Out-Null; w32tm /resync /force; exit 0"]);
    note('clock restored (started ${realStart.toIso8601String()}, now ${now.toIso8601String()})');
    saveLog();
    await driver.close();
    if (!ok && exitCode == 0) exitCode = 1;
  }
}
