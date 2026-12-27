/// A second WM_CLOSE must never create another dialog or approve an exit
/// while the first request is waiting on a decision.
class DesktopExit {
  bool _pending = false;
  bool get pending => _pending;

  Future<bool> request({
    required bool Function() busy,
    required Future<bool> Function() confirm,
    required Future<bool> Function() backup,
    required Future<void> Function() shutdown,
    required void Function(Object, StackTrace) onError,
  }) async {
    if (_pending) return false;
    _pending = true;
    try {
      if (busy() || !await confirm() || busy() || !await backup() || busy()) {
        return false;
      }
      await shutdown();
      return true;
    } catch (error, stack) {
      // The framework reports observer exceptions and otherwise allows exit.
      onError(error, stack);
      return false;
    } finally {
      _pending = false;
    }
  }
}
