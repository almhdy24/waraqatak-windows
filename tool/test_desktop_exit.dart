import 'dart:async';

import 'package:warqatek/desktop/desktop_exit.dart';

void check(bool ok, String message) {
  if (!ok) throw StateError(message);
}

Future<void> main() async {
  final exit = DesktopExit();
  var busy = false;
  var backups = 0;
  var shutdowns = 0;
  var errors = 0;
  Future<bool> request({
    Future<bool> Function()? confirm,
    bool backedUp = true,
  }) => exit.request(
    busy: () => busy,
    confirm: confirm ?? () async => true,
    backup: () async {
      backups++;
      return backedUp;
    },
    shutdown: () async {
      shutdowns++;
    },
    onError: (_, _) {
      errors++;
    },
  );

  busy = true;
  check(!await request(), 'restore must veto exit');
  busy = false;
  final dialog = Completer<bool>();
  final first = request(confirm: () => dialog.future);
  check(!await request(), 'second close during confirmation');
  dialog.complete(false);
  check(!await first && backups == 0, 'return to work');
  check(
    !await request(
      confirm: () async {
        busy = true;
        return true;
      },
    ),
    'restore started while confirming',
  );
  busy = false;
  check(
    !await request(confirm: () async => throw StateError('dialog')),
    'failed confirmation must keep the window open',
  );
  check(errors == 1 && backups == 0, 'failure must be reported');
  check(!await request(backedUp: false) && shutdowns == 0, 'backup veto');
  for (var i = 0; i < 3; i++) {
    check(await request(), 'clean exit cycle $i');
  }
  check(backups == 4 && shutdowns == 3 && !exit.pending, 'cleanup counts');
}
