import '../sync/sync_gate.dart';
import 'app_localizations.dart';

/// Device sync strings (contract section 12). Plain words for shop owners:
/// no "replica", "epoch" or "vector". Listed in docs/WINDOWS_TERMINOLOGY.md.
extension SyncStrings on AppLocalizations {
  String _p(String ar, String en) => isArabic ? ar : en;

  // Device sync
  String get syncTitle => _p('مزامنة الأجهزة', 'Device sync');
  String get syncSettingsEntry => _p('مزامنة الأجهزة', 'Device sync');
  /// Sync is a beta feature (owner decision, 1.7.0): labelled wherever it
  /// is offered, with a short note on its home screen.
  String get syncBetaBadge => _p('تجريبي', 'Beta');
  String get syncBetaNote => _p(
    'المزامنة ميزة تجريبية وقد تحدث فيها أخطاء. خذ نسخة احتياطية بانتظام. نحفظ نسخة احتياطية تلقائياً قبل استبدال أي بيانات.',
    'Sync is a beta feature and errors can happen. Keep regular backups. A backup is saved automatically before any data is replaced.',
  );
  String get syncSettingsSubtitle => _p(
    'فواتيرك وأصنافك على الهاتف والكمبيوتر',
    'See invoices and items on the phone and PC',
  );
  String get linkDevice => _p('ربط هاتف', 'Link a phone');
  String get syncNow => _p('مزامنة الآن', 'Sync now');
  String get linkedDevices => _p('الأجهزة المرتبطة', 'Linked devices');
  String get syncPause => _p('إيقاف المزامنة مؤقتاً', 'Pause sync');
  String get syncResume => _p('استئناف المزامنة', 'Resume sync');
  String get syncLog => _p('سجل المزامنة', 'Sync log');
  String get syncConflicts => _p('مراجعة التغييرات', 'Review changes');
  String get syncIntro =>
      _p('أين توجد بيانات المحل الآن؟', 'Where is the shop data now?');
  String get syncStart => _p('استخدام بيانات الكمبيوتر', 'Use the PC data');
  String get syncStartNote => _p(
    'نحفظ نسخة احتياطية أولاً. قد يتغيّر متوسط تكلفة بعض الأصناف عند مراجعة المخزون. قد يستغرق التجهيز بضع دقائق.',
    'We save a backup first. Reviewing stock may change some average item costs. Setup may take a few minutes.',
  );
  String get syncPrivacy => _p(
    'تُنقل بياناتك مشفّرة بين أجهزتك. لا يستطيع الخادم قراءتها. لا تنتقل كلمات المرور أو مفتاح الترخيص أو إعدادات الطابعة.',
    'Data is encrypted between devices. The server cannot read it. Passwords, the licence key and printer settings are excluded.',
  );
  String get syncFirstProgress => _p(
    'نجهّز بيانات المحل. اترك ورقتك مفتوحاً حتى يكتمل التجهيز.',
    'Preparing shop data. Keep Waraqatak open until setup finishes.',
  );
  String get syncImportingNote => _p(
    'نحفظ نسخة احتياطية ونستلم بيانات المحل. اترك ورقتك مفتوحاً.',
    'Backing up this device and receiving shop data. Keep Waraqatak open.',
  );
  String get syncStatusLocal => _p('عبر شبكة المحل', 'Over the shop network');
  String get syncStatusInternet => _p('عبر الإنترنت', 'Over the internet');
  String get syncStatusOffline =>
      _p('في انتظار الاتصال', 'Waiting for a connection');
  String get syncStatusPaused => _p('المزامنة متوقفة مؤقتاً', 'Sync paused');
  String get syncStatusSyncing => _p('المزامنة جارية…', 'Syncing…');
  String get syncStatusAttention =>
      _p('تحتاج المزامنة إلى متابعة', 'Sync needs attention');
  String get syncNever => _p('لم يحدث اتصال بعد', 'No connection yet');
  String syncLastAt(String when) => _p('آخر اتصال $when', 'Last contact $when');
  String get syncWaitingPhone => _p(
    'افتح ورقتك على الهاتف وتأكد من اتصال الجهازين.',
    'Open Waraqatak on the phone and check both connections.',
  );
  String get syncLimits => _p(
    'لا تنتقل الصور والشعارات وملفات الأختام وبعض مبالغ المرتجعات. عند الربط تحلّ بيانات الجهاز الرئيسي محلّ بيانات الجهاز المستقبِل.',
    'Images, logos, seal files and some return amounts are excluded. Linking replaces the receiving device’s data with the main device’s data.',
  );
  String get syncPausedBanner => _p(
    'المزامنة متوقفة مؤقتاً على هذا الجهاز.',
    'Sync is paused on this device.',
  );
  String get syncRestoreBanner => _p(
    'لم يكتمل استلام بيانات المحل. افتح ورقتك على الجهاز الآخر واختر «مزامنة الآن». انتظر اكتمال الاستلام قبل إضافة فواتير جديدة.',
    'Shop data is still incomplete. Open Waraqatak on the other device and choose Sync now. Wait for the transfer to finish before adding invoices.',
  );

  // Access and availability
  String syncBlockText(SyncBlock block) => switch (block) {
    SyncBlock.none => '',
    SyncBlock.ownerOff => _p(
      'لم تبدأ المزامنة على هذا الجهاز بعد.',
      'Sync has not been set up on this device.',
    ),
    SyncBlock.serviceOff => _p(
      'المزامنة غير متاحة حالياً. يمكنك متابعة العمل والمحاولة لاحقاً.',
      'Sync is temporarily unavailable. Keep working and try again later.',
    ),
    SyncBlock.updateRequired => _p(
      'يتطلب تشغيل المزامنة إصداراً أحدث. حدّث ورقتك.',
      'Sync requires a newer version. Update Waraqatak.',
    ),
    SyncBlock.licenceNeeded => _p(
      'تحتاج المزامنة إلى ترخيص أو تجربة سارية. افتح «التفعيل والترخيص».',
      'Sync requires an active licence or trial. Open License.',
    ),
    SyncBlock.licenceNeedsInternet => _p(
      'نحتاج إلى التحقق من الترخيص. اتصل بالإنترنت ثم أعد فتح ورقتك.',
      'The licence needs verification. Connect to the internet and reopen Waraqatak.',
    ),
    SyncBlock.paused => _p(
      'اختر «استئناف المزامنة» للمتابعة.',
      'Choose Resume sync to continue.',
    ),
  };

  // Current issues
  String syncErrorText(String code) => switch (code) {
    'offline' => _p(
      'لا يوجد اتصال بالإنترنت. تحقق من الشبكة وأعد المحاولة.',
      'No internet connection. Check the network and retry.',
    ),
    'server_unreachable' => _p(
      'تعذّر الوصول إلى خدمة ورقتك. أعد المحاولة بعد قليل أو جرّب شبكة أخرى.',
      'Waraqatak could not be reached. Retry shortly or try another network.',
    ),
    'transport' => _p(
      'تعذّر الاتصال الآن. تأكد من الشبكة وأعد المحاولة.',
      'Could not connect. Check the network and retry.',
    ),
    'server_busy' || 'busy' || 'rate_limited' || 'unavailable' => _p(
      'الخدمة مشغولة حالياً. أعد المحاولة بعد قليل.',
      'The service is busy. Try again shortly.',
    ),
    'clock_skew' || 'hlc_far_ahead' => _p(
      'يختلف الوقت بين الجهازين. اضبط التاريخ والوقت والمنطقة الزمنية على الجهازين ثم أعد المحاولة.',
      'The device clocks differ. Check the date, time and time zone on both devices, then retry.',
    ),
    'protocol_mismatch' || 'schema_mismatch' || 'unknown_method' => _p(
      'إصدارا ورقتك غير متوافقين. حدّث التطبيق على الجهازين.',
      'The app versions are incompatible. Update Waraqatak on both devices.',
    ),
    'sync_disabled' => _p(
      'المزامنة غير متاحة حالياً. تابع العمل وحاول لاحقاً.',
      'Sync is temporarily unavailable. Keep working and try again later.',
    ),
    'relay_disabled' => _p(
      'المزامنة عبر الإنترنت غير متاحة حالياً. جرّب شبكة المحل إن أمكن.',
      'Internet sync is unavailable. Try the shop network if available.',
    ),
    'relay_route_missing' || 'not_found' => _p(
      'خدمة المزامنة عبر الإنترنت غير متاحة. أرسل تقرير المزامنة إلى الدعم.',
      'Internet sync is unavailable. Send the sync report to support.',
    ),
    'key_scope_missing' || 'denied' => _p(
      'هذا الإصدار لا يدعم المزامنة عبر الإنترنت. حدّث ورقتك.',
      'This version cannot use internet sync. Update Waraqatak.',
    ),
    'flags_missing' => _p(
      'لم تصل إعدادات المزامنة بعد. تأكد من الاتصال وأعد المحاولة.',
      'Sync settings have not arrived yet. Check the connection and retry.',
    ),
    'cloud_not_configured' || 'invalid_key' || 'method_not_allowed' => _p(
      'تعذّر إعداد خدمة المزامنة. حدّث ورقتك أو تواصل مع الدعم.',
      'Sync could not be configured. Update Waraqatak or contact support.',
    ),
    'licence_required' || 'licence_invalid' => _p(
      'الترخيص أو التجربة غير سارية. افتح «التفعيل والترخيص» للتحقق.',
      'The licence or trial is inactive. Open License to check.',
    ),
    'hello_required' || 'licence_stale' => _p(
      'نحتاج إلى التحقق من الترخيص مجدداً. أعد المحاولة وأنت متصل بالإنترنت.',
      'The licence needs another check. Retry while online.',
    ),
    'licence_legacy_key' => _p(
      'هذا الترخيص يحتاج إلى تحديث لتشغيل المزامنة. تواصل مع الدعم.',
      'This licence needs an update for sync. Contact support.',
    ),
    'licence_not_activated' => _p(
      'لم يكتمل تفعيل الجهاز. افتح «التفعيل والترخيص» وأنت متصل بالإنترنت.',
      'Device activation is incomplete. Open License while online.',
    ),
    'lan_bind_failed' => _p(
      'تعذّر الاتصال عبر شبكة المحل. راجع مساعدة الشبكة أو استخدم الإنترنت.',
      'The shop network is unavailable. Open network help or use the internet.',
    ),
    'device_revoked' => _p(
      'أُلغي ربط هذا الجهاز. بياناته ما زالت عليه. راجع الأجهزة المرتبطة على الجهاز الرئيسي.',
      'This device was unlinked. Its data remains here. Check Linked devices on the main device.',
    ),
    'unknown_device' => _p(
      'لم يكتمل تسجيل الجهاز. افتح ورقتك على الجهاز الرئيسي ثم أعد المحاولة.',
      'Device registration is incomplete. Open Waraqatak on the main device and retry.',
    ),
    'device_cap' => _p(
      'الحد الأقصى كمبيوتر واحد و٣ هواتف. ألغِ ربط جهاز قديم للمتابعة.',
      'The limit is one PC and three mobile devices. Unlink an old device to continue.',
    ),
    'pc_already_linked' => _p(
      'يوجد كمبيوتر مرتبط بالفعل. ألغِ ربطه أولاً إذا أردت استبداله.',
      'A PC is already linked. Unlink it first to replace it.',
    ),
    'qr_expired' => _p(
      'انتهت صلاحية الرمز. اختر «رمز جديد» وأعد المحاولة.',
      'The code expired. Choose New code and retry.',
    ),
    'qr_expired_join' => _p(
      'انتهت صلاحية الرمز. اختر «رمز جديد» على الهاتف ثم أعد المحاولة.',
      'The code expired. Choose New code on the phone and retry.',
    ),
    'qr_used' || 'pairing_slot_used' => _p(
      'استُخدم الرمز بالفعل. أنشئ رمزاً جديداً على الجهاز الرئيسي.',
      'This code has already been used. Create a new code on the main device.',
    ),
    'qr_invalid' || 'invalid_pairing' => _p(
      'تعذّر قراءة رمز الربط. استخدم رمزاً جديداً أو انسخ نص الربط كاملاً.',
      'The link code could not be read. Use a new code or copy the complete link text.',
    ),
    'pairing_rejected' => _p(
      'لم يكتمل الربط. ابدأ من جديد إذا أردت المحاولة مرة أخرى.',
      'Linking did not finish. Start again to retry.',
    ),
    'paste_empty' => _p(
      'الصق نص الربط كاملاً للمتابعة.',
      'Paste the complete link text to continue.',
    ),
    'code_invalid' => _p(
      'الرمز غير مكتمل. أدخل الخانات العشر كما تظهر على الهاتف.',
      'The code is incomplete or invalid. Enter all 10 characters shown on the phone.',
    ),
    'code_not_found' => _p(
      'لم نجد الرمز. راجعه أو اختر «رمز جديد» على الهاتف.',
      'Code not found. Check it or choose New code on the phone.',
    ),
    'code_mismatch' => _p(
      'الرقمان مختلفان. لا تؤكد الربط. على الهاتف، ألغِ ربط هذا الكمبيوتر إن ظهر في «الأجهزة المرتبطة»، ثم ابدأ من جديد.',
      'The numbers differ. Do not confirm. On the phone, unlink this PC if it appears in Linked devices, then start again.',
    ),
    'already_member' => _p(
      'هذا الجهاز مرتبط بالفعل. افتح «الأجهزة المرتبطة» لمراجعة الربط.',
      'This device is already linked. Open Linked devices to review it.',
    ),
    'not_member' => _p(
      'لم يبدأ الربط على هذا الجهاز. ارجع إلى مزامنة الأجهزة للبدء.',
      'Linking has not started on this device. Return to Device sync to begin.',
    ),
    'not_admin' || 'primary_only' => _p(
      'هذا الإجراء متاح على الجهاز الرئيسي. افتح ورقتك عليه للمتابعة.',
      'This action is available on the main device. Open Waraqatak there to continue.',
    ),
    'leave_offline' => _p(
      'توقفت المزامنة على هذا الجهاز دون اتصال. راجع «الأجهزة المرتبطة» على الجهاز الرئيسي وألغِ ربطه إن ظهر.',
      'Sync stopped while offline. Check Linked devices on the main device and unlink this device if listed.',
    ),
    'group_quota' => _p(
      'امتلأت مساحة المزامنة المخصّصة للمحل. تواصل مع الدعم لزيادة المساحة.',
      'The shop’s sync storage is full. Contact support for more space.',
    ),
    'too_large' => _p(
      'تعذّر نقل بعض البيانات لأن حجمها يتجاوز الحد المسموح. حدّث ورقتك على الجهازين، وإن تكرر ذلك فأرسل التقرير إلى الدعم.',
      'Some data exceeds the transfer size limit. Update Waraqatak on both devices. If this continues, send the report to support.',
    ),
    'cursor_expired' || 'snapshot_unavailable' || 'relay_gap' => _p(
      'ننتظر بيانات أحدث من الجهاز الآخر. افتح ورقتك عليه واختر «مزامنة الآن».',
      'Waiting for newer data from the other device. Open Waraqatak there and choose Sync now.',
    ),
    'snapshot_key_missing' || 'no_group_key' => _p(
      'لم يكتمل تجهيز الاتصال الآمن. افتح ورقتك على الجهاز الرئيسي وأعد المزامنة.',
      'Secure access is not ready yet. Open Waraqatak on the main device and sync again.',
    ),
    'needs_snapshot' => _p(
      'لم يكتمل استلام بيانات المحل. افتح ورقتك على الجهاز الآخر وأعد المزامنة.',
      'Shop data is incomplete. Open Waraqatak on the other device and sync again.',
    ),
    'finish_disconnect' => _p(
      'تمت الاستعادة وبقي فصل الجهاز. افتح «إيقاف الربط والاستعادة» واختر إيقاف المزامنة على هذا الجهاز. لا تستعد النسخة مرة أخرى.',
      'Restore finished. Use Disconnect and restore to stop sync on this device. Do not restore the copy again.',
    ),
    'join_local_changes' => _p(
      'تغيّرت بيانات هذا الجهاز أثناء الربط. أوقفنا الربط لحمايتها. راجع آخر المبيعات واحفظ نسخة احتياطية قبل المحاولة مجددًا.',
      'Data changed during linking. Linking stopped to protect your records. Review recent sales and back up this device before retrying.',
    ),
    'leave_pending_history' => _p(
      'لم نفصل الجهاز. قد تكون هناك معاملات سابقة لم تصل إلى جهاز آخر ولا تظهر في النسخة الحالية. احتفظ ببيانات الجهاز وتواصل مع الدعم قبل إعادة الربط.',
      'The device is still linked. Earlier transactions may be missing from this copy and other devices. Keep the data on this device and contact support before relinking.',
    ),
    'restore_pending_edits' => _p(
      'توقفت المزامنة لحماية تغييرات محلية. احفظ نسخة جديدة. إذا كانت هناك فواتير مفقودة، تواصل مع الدعم قبل إيقاف المزامنة. لن نفصل الجهاز إذا تعذّر تأكيد وصول المعاملات السابقة.',
      'Sync stopped to protect local edits. Save a new backup. If invoices are missing, contact support before disconnecting. Disconnection stops if delivery of earlier transactions is unconfirmed.',
    ),
    'verify_failed' => _p(
      'تعذّر التأكد من تطابق البيانات. أرسل تقرير المزامنة إلى الدعم للمراجعة.',
      'The data could not be verified. Send the sync report to support for review.',
    ),
    'paid_mismatch' => _p(
      'بعض مبالغ الفواتير أو المشتريات لا تطابق الدفعات المسجّلة. افتح «فحص سلامة البيانات» لمراجعتها قبل بدء المزامنة.',
      'Some invoice or purchase amounts differ from their recorded payments. Open Data Health & Diagnostics before starting sync.',
    ),
    'seal_before_restore_failed' || 'seal_before_restore' => _p(
      'تعذّر تجهيز بعض التغييرات قبل الاستعادة. راجع التغييرات الأخيرة وتواصل مع الدعم إذا لم تظهر.',
      'Some changes could not be prepared before the restore. Check recent changes and contact support if any are missing.',
    ),
    'no_safety_backup' => _p(
      'النسخة الاحتياطية المطلوبة غير متاحة. راجع النسخ الاحتياطية في الإعدادات.',
      'The required backup is unavailable. Check backups in Settings.',
    ),
    'secret_storage' => _p(
      'تعذّر حفظ معلومات الاتصال الآمن. أعد تشغيل الجهاز وحاول مجدداً.',
      'Secure connection details could not be saved. Restart the device and retry.',
    ),
    'group_mismatch' || 'invalid_group' => _p(
      'بيانات الربط لا تخص الجهاز المطلوب. راجع الأجهزة المرتبطة وابدأ برمز جديد.',
      'The link does not match the intended devices. Check Linked devices and start with a new code.',
    ),
    'group_not_found' || 'group_exists' => _p(
      'تعذّر تأكيد الربط. افتح ورقتك على الجهاز الرئيسي وأعد المحاولة.',
      'Linking could not be confirmed. Open Waraqatak on the main device and retry.',
    ),
    'bad_signature' ||
    'bad_envelope' ||
    'equivocation' ||
    'replica_not_owned' ||
    'wrap_open_failed' => _p(
      'تعذّر التحقق من بعض البيانات الواردة. أرسل تقرير المزامنة إلى الدعم.',
      'Some incoming data could not be verified. Send the sync report to support.',
    ),
    'replayed_request' ||
    'invalid_cursor' ||
    'invalid_input' ||
    'invalid_json' => _p(
      'تعذّر إكمال الطلب. أعد المحاولة، وإن تكرر ذلك فأرسل التقرير إلى الدعم.',
      'The request could not be completed. Retry and send the report to support if it continues.',
    ),
    'append_delete_ignored' || 'delete_blocked' => _p(
      'تعذّر تطبيق أحد التغييرات. راجع السجل وتواصل مع الدعم عند الحاجة.',
      'A change could not be applied. Review the log and contact support if needed.',
    ),
    'owner_off' => _p(
      'لم تبدأ المزامنة بعد. اختر مصدر بيانات المحل للبدء.',
      'Sync is not set up. Choose the shop data source to begin.',
    ),
    'paused' => _p(
      'المزامنة متوقفة مؤقتاً. اختر «استئناف المزامنة».',
      'Sync is paused. Choose Resume sync.',
    ),
    _ => _p(
      'تعذّر إكمال المزامنة. أعد المحاولة، وإن تكررت المشكلة فأرسل التقرير إلى الدعم.',
      'Sync could not finish. Retry and send the report to support if the problem continues.',
    ),
  };

  // History
  String syncLogText(String code) => switch (code) {
    'session_lan_ok' => _p('تمت المزامنة عبر الواي فاي', 'Synced over Wi-Fi'),
    'session_relay_ok' => _p(
      'تمت المزامنة عبر الإنترنت',
      'Synced over the internet',
    ),
    'stock_baseline' => _p('اكتمل تجهيز بيانات المخزون', 'Stock data prepared'),
    'link_delivered_to_pc' => _p(
      'أُرسلت دعوة الربط إلى الكمبيوتر',
      'Link invitation sent to the PC',
    ),
    'key_delivery' => _p('تم تحديث الاتصال الآمن', 'Secure connection updated'),
    'snapshot_not_newer' => _p(
      'البيانات الحالية أحدث أو مماثلة',
      'Current data is the same or newer',
    ),
    _ => _p('سُجّل نشاط للمزامنة', 'Sync activity recorded'),
  };

  String syncLogLine(String level, String code) {
    if (level == 'info') {
      return syncLogText(code);
    }
    for (final prefix in ['flags_', 'short_code_']) {
      if (code.startsWith(prefix) && code != 'flags_missing') {
        return syncErrorText(code.substring(prefix.length));
      }
    }
    return syncErrorText(code);
  }

  // Inviting a phone
  String get linkStep1 => _p(
    'على الهاتف، افتح الإعدادات ثم «مزامنة الأجهزة».',
    'On the phone, open Settings and choose Device sync.',
  );
  String get linkStep2 => _p(
    'اختر «مسح رمز الكمبيوتر» على الهاتف وامسح الرمز أدناه.',
    'Choose Scan the PC code on the phone and scan the code below.',
  );
  String get linkStep3 => _p(
    'وافق على الطلب، ثم قارن الأرقام الستة على الجهازين.',
    'Approve the request, then compare the six digits on both devices.',
  );
  String linkExpiresIn(int seconds) =>
      _p('ينتهي الرمز خلال $seconds ثانية', 'Code expires in $seconds s');
  String get linkNewCode => _p('رمز جديد', 'New code');
  String get linkCodeExpired => _p(
    'انتهت صلاحية الرمز. اختر «رمز جديد».',
    'Code expired. Choose New code.',
  );
  String get linkWaitingScan =>
      _p('في انتظار مسح الرمز…', 'Waiting for the scan…');
  String linkRequestFrom(String name, String platform) =>
      _p('طلب ربط من $name ($platform)', 'Link request from $name ($platform)');
  String get linkCompare => _p(
    'هل تعرف هذا الجهاز؟ بعد الموافقة سيظهر الرقم عليه للمقارنة.',
    'Do you recognize this device? After approval, it will display the number for comparison.',
  );
  String get linkApprove => _p('الموافقة على الربط', 'Approve link');
  String get linkReject => _p('رفض', 'Reject');
  String get linkApproved => _p(
    'تمت الموافقة. قارن الأرقام الستة ثم أكّد الربط على الهاتف إذا تطابقت.',
    'Approved. Compare the six digits and confirm on the phone if they match.',
  );
  String get linkApprovedCheck => _p(
    'إذا اختلف الرقمان، لا تؤكد الربط وألغِ ربط الجهاز من هنا.',
    'If the numbers differ, do not confirm. Unlink the device here.',
  );
  String get linkUnlinkNow => _p('إلغاء ربط هذا الجهاز', 'Unlink this device');
  String get linkRejected => _p(
    'رُفض الطلب. يمكنك إنشاء رمز جديد.',
    'Request rejected. You can create a new code.',
  );
  String get linkCopyText => _p('نسخ نص الربط', 'Copy link text');
  String get platformPhone => _p('هاتف', 'Phone');
  String get platformWindows => _p('كمبيوتر ويندوز', 'Windows PC');
  String linkCodeSemantics(String digits) => _p(
    'رقم التحقق من اليسار إلى اليمين، $digits',
    'Verification digits, left to right, $digits',
  );
  String get linkQrSemantics => _p(
    'رمز ربط صالح لدقيقتين ولمرة واحدة.',
    'Link code valid for two minutes and one use.',
  );

  // Receiving data on this PC
  String get importFromPhone => _p('استيراد من الهاتف', 'Import from phone');
  String get joinTitle => _p('استلام بيانات الهاتف', 'Receive phone data');
  String get joinStep1 => _p(
    'على الهاتف، افتح «مزامنة الأجهزة» واختر «ربط كمبيوتر».',
    'On the phone, open Device sync and choose Link a PC.',
  );
  String get joinStep2 => _p(
    'اختر «مسح رمز الكمبيوتر» على الهاتف وامسح الرمز المعروض هنا.',
    'Choose Scan the PC code on the phone and scan the code shown here.',
  );
  String get joinStep3 => _p(
    'وافق على الهاتف، ثم قارن الأرقام الستة على الجهازين.',
    'Approve on the phone, then compare the six digits on both devices.',
  );
  String get joinScanTitle =>
      _p('امسح هذا الرمز بالهاتف', 'Scan this code with the phone');
  String get joinScanSteps => _p(
    'على الهاتف، اختر «ربط كمبيوتر» ثم «مسح رمز الكمبيوتر».',
    'On the phone, choose Link a PC, then Scan the PC code.',
  );
  String get joinScanRenews => _p(
    'يتجدد الرمز تلقائياً. سننتقل للخطوة التالية بعد مسحه.',
    'The code refreshes automatically. The next step opens after scanning.',
  );
  String get joinScanSemantics => _p(
    'رمز يمسحه الهاتف لإرسال دعوة الربط.',
    'Code for the phone to scan and send the invitation.',
  );
  String get joinCodeTitle => _p('إدخال الرمز القصير', 'Enter short code');
  String get joinCodeNote => _p(
    'أدخل الخانات العشر الظاهرة على الهاتف. يمكن تجاهل الشرطات والمسافات.',
    'Enter the 10 characters displayed on the phone. Spaces and dashes are optional.',
  );
  String get joinPasteTitle => _p('لصق نص الربط', 'Paste link text');
  String get joinField => _p('نص الربط من الهاتف', 'Link text from the phone');
  String get joinContinue => _p('متابعة', 'Continue');
  String get joinWaiting => _p(
    'أُرسل الطلب. وافق عليه على الهاتف.',
    'Request sent. Approve it on the phone.',
  );
  String get joinCompare => _p(
    'هل يظهر الرقم نفسه على الهاتف؟',
    'Does the phone show the same number?',
  );
  String get joinConfirm => _p(
    'الرقم مطابق، استلام بيانات الهاتف',
    'Numbers match, receive phone data',
  );
  String get joinMismatch => _p('الرقمان مختلفان', 'Numbers differ');
  String get joinReplaceNote => _p(
    'سنحفظ نسخة احتياطية من بيانات الكمبيوتر، ثم نستبدلها ببيانات الهاتف. لن ندمج البيانات.',
    'We will back up the PC, then replace its data with the phone data. The two sets of data will not be merged.',
  );
  String get joinDone => _p('تم ربط الجهازين.', 'Devices linked.');
  String get joinNeedsLicence => _p(
    'يتطلب الربط ترخيصاً أو تجربة سارية. افتح «التفعيل والترخيص» للمتابعة.',
    'Linking requires an active licence or trial. Open License to continue.',
  );
  String get joinNeedsInternet => _p(
    'يحتاج الجهازان إلى الإنترنت لإتمام الربط.',
    'Both devices need internet access to link.',
  );

  String joinErrorText(String code) => switch (code) {
    'relay_disabled' => _p(
      'الربط بهذه الطريقة يحتاج إلى الإنترنت. حاول لاحقاً.',
      'This linking method requires internet access. Try again later.',
    ),
    'qr_expired' => syncErrorText('qr_expired_join'),
    _ => syncErrorText(code),
  };

  // Device management and review
  String get thisDevice => _p('هذا الجهاز', 'This device');
  String get adminBadge => _p('الجهاز الرئيسي', 'Main device');
  String get deviceRemoved => _p('أُلغي ربطه', 'Unlinked');
  String get unlinkDevice => _p('إلغاء الربط', 'Unlink');
  String unlinkConfirmTitle(String name) =>
      _p('إلغاء ربط «$name»؟', 'Unlink "$name"?');
  String get unlinkExplain => _p(
    'ستتوقف مشاركة التغييرات مع هذا الجهاز. ستبقى البيانات الموجودة عليه وعلى أجهزتك الأخرى.',
    'This device will stop exchanging changes. Existing data stays on this and the other devices.',
  );
  String get leaveGroup =>
      _p('إيقاف المزامنة على هذا الكمبيوتر', 'Stop sync on this PC');
  String get leaveExplain => _p(
    'ستبقى بيانات هذا الجهاز عليه. لن تصل التغييرات غير المرسلة إلى الأجهزة الأخرى. اختر «مزامنة الآن» قبل الإيقاف إن أمكن.',
    'Data stays on this device. Unsent changes will not reach the other devices. Choose Sync now before stopping if possible.',
  );
  String get conflictsEmpty =>
      _p('لا توجد تغييرات تحتاج إلى مراجعة.', 'No changes need review.');
  String get conflictsExplain => _p(
    'بعض التغييرات تحتاج إلى مراجعتك. راجع كل حالة قبل اختيار الإجراء المناسب.',
    'Some changes need review. Check each item before choosing an action.',
  );
  String conflictDocument(String number) =>
      _p('المستند $number', 'Document $number');
  String get conflictKeep => _p('إبقاء النسخة الحالية', 'Keep current version');
  String get conflictReapply => _p(
    'تطبيق النسخة الأخرى كتعديل جديد',
    'Apply other version as a new edit',
  );
  String get conflictKindEdit =>
      _p('عُدّل المستند على جهازين', 'Edited on two devices');
  String get conflictKindAfterDelete =>
      _p('عُدّل المستند بعد حذفه', 'Edited after deletion');
  String get conflictKindNumber =>
      _p('استُخدم الرقم نفسه على جهازين', 'Same number used on two devices');
  String get conflictKindClosed => _p(
    'المستند ضمن فترة محاسبية مقفلة',
    'Document belongs to a closed period',
  );
  String get conflictKindOther => _p('تغيير لم يُطبّق', 'Change not applied');
  String get rollbackTitle =>
      _p('استعادة النسخة الاحتياطية', 'Restore safety backup');
  String get rollbackExplain => _p(
    'سنحفظ نسخة أمان من بياناتك الحالية، ثم نعيد النسخة القديمة ونفصل هذا الجهاز. لن تظهر التغييرات الأحدث هنا، وستتوقف الاستعادة إذا لم نتأكد من وصول التغييرات إلى جهاز آخر.',
    'We will save a safety copy of your current data, restore the older backup and disconnect this device. Later changes will no longer appear here. Restore stops if delivery to another device cannot be confirmed.',
  );
  String get adminOnlyReadOnly => _p(
    'هذه الصفحة للعرض فقط. يمكنك تعديلها من الجهاز الرئيسي.',
    'This page is read-only. Make changes on the main device.',
  );

  // Help and support
  String get firewallTitle =>
      _p('مساعدة الاتصال بالهاتف', 'Phone connection help');
  String get firewallSteps => _p(
    '١. تأكد من اتصال الجهازين بشبكة المحل نفسها. ٢. على شبكة موثوقة، اسمح لورقتك بالاتصال عبر الشبكات الخاصة في ويندوز. ٣. إذا لم يظهر الطلب، افتح جدار حماية ويندوز ثم «السماح لتطبيق» وفعّل ورقتك ضمن «خاص».',
    '1. Check both devices use the same shop network. 2. On a trusted network, allow Waraqatak access to private networks in Windows. 3. If the prompt is missing, open Windows Firewall, choose Allow an app and enable Waraqatak under Private.',
  );
  String get firewallAdvanced => _p(
    'للفني المختص. يتيح الأمر التالي اتصال ورقتك عبر الشبكات الخاصة فقط. يتطلب تشغيل موجه الأوامر كمسؤول.',
    'For technicians. This command allows Waraqatak on private networks only. Run Command Prompt as administrator.',
  );
  String get copyCommand => _p('نسخ الأمر', 'Copy command');
  String get copied => _p('تم النسخ', 'Copied');
  String get diagTitle => _p('تقرير المزامنة', 'Sync report');
  String get diagEntry => _p('تقرير المزامنة للدعم', 'Sync report for support');
  String get diagIntro => _p(
    'يساعد التقرير فريق الدعم. لا يتضمن كلمات المرور أو المفاتيح أو أسماء العملاء أو المبالغ أو محتوى المستندات.',
    'This report helps support. It excludes passwords, keys, customer names, amounts and document contents.',
  );
  String get diagCopy => _p('نسخ التقرير', 'Copy report');
  String get diagSave => _p('حفظ التقرير', 'Save report');
  String get diagCopied => _p('تم نسخ التقرير.', 'Report copied.');
  String get diagSaved => _p('تم حفظ التقرير.', 'Report saved.');
  String get diagFailed => _p(
    'تعذّر إعداد التقرير. أعد المحاولة.',
    'Could not prepare the report. Try again.',
  );
  String get diagSaveFailed => _p(
    'تعذّر حفظ التقرير. اختر مكاناً آخر أو انسخ التقرير.',
    'Could not save the report. Choose another location or copy the report.',
  );

  // Status and actions
  String get syncStatusNotSetUp =>
      _p('لم تبدأ المزامنة بعد', 'Sync is not set up');
  String get syncStatusReady => _p('جاهز لربط جهاز', 'Ready to link a device');
  String get syncStatusActive => _p('المزامنة مفعّلة', 'Sync active');
  String get syncStatusWaitingPeer =>
      _p('في انتظار الجهاز الآخر', 'Waiting for the other device');
  String get syncStatusWaitingData =>
      _p('في انتظار بيانات المحل', 'Waiting for shop data');
  String get syncStatusReview =>
      _p('تغييرات تحتاج إلى مراجعة', 'Changes need review');
  String get syncMoreOptions => _p('المزيد من الخيارات', 'More options');
  String get syncAdvanced => _p('إعدادات متقدمة', 'Advanced');
  String get syncDangerTitle =>
      _p('إيقاف الربط والاستعادة', 'Disconnect and restore');
  String get syncPrivacyTitle => _p('خصوصية البيانات', 'Data privacy');
  String get syncLimitsTitle =>
      _p('ما البيانات التي تنتقل؟', 'What data is transferred?');
  String get syncSourcePc => _p('على الكمبيوتر', 'On the PC');
  String get syncSourcePhone => _p('على الهاتف', 'On the phone');
  String get syncReplaceSummary => _p(
    'نحفظ نسخة احتياطية قبل استبدال بيانات الجهاز المستقبِل. لا ندمج البيانات.',
    'We back up the receiving device before replacing its data. Data is never merged.',
  );
  String get syncNoPhoneYet => _p(
    'الكمبيوتر جاهز. اربط هاتفاً للبدء.',
    'The PC is ready. Link a phone to begin.',
  );
  String get syncPreviousDevices =>
      _p('أجهزة أُلغي ربطها', 'Previously linked devices');
  String get syncHistoryEmpty =>
      _p('لا يوجد نشاط مسجّل بعد.', 'No activity recorded yet.');
  String get syncViewDetails => _p('عرض التفاصيل', 'View details');
  String get syncCheckLicence => _p('التحقق من الترخيص', 'Check licence');
  String get syncOpenLicence => _p('فتح التفعيل والترخيص', 'Open License');
  String get syncOpenHealth =>
      _p('فتح فحص سلامة البيانات', 'Open Data Health & Diagnostics');
  String get linkOtherMethods => _p('طرق ربط أخرى', 'Other linking methods');
  String get linkUseShortCode => _p('استخدام الرمز القصير', 'Use short code');
  String get linkSending => _p('نرسل دعوة الربط…', 'Sending invitation…');
  String get joinSending => _p('نرسل طلب الربط…', 'Sending link request…');
  String get joinCancel => _p('إلغاء الطلب', 'Cancel request');
  String get joinComplete => _p(
    'اكتمل الربط واستلام البيانات.',
    'Linking and data transfer completed.',
  );
  String get joinIncomplete => _p(
    'تم الربط. ننتظر اكتمال استلام البيانات.',
    'Devices linked. Waiting for the data transfer to finish.',
  );
  String get joinCodeExample =>
      _p('مثال ‎7K4Q-M9XA-2C‎', 'Example 7K4Q-M9XA-2C');
  String get diagShowReport => _p('عرض التقرير', 'View report');
  String get diagPreparing => _p('نجهّز التقرير…', 'Preparing report…');
  String conflictReference(String id) => _p('المرجع $id', 'Reference $id');
  String get conflictEditHelp => _p(
    'توجد نسختان من المستند. يمكنك إبقاء الحالية أو تطبيق الأخرى كتعديل جديد.',
    'Two versions are available. Keep the current one or apply the other as a new edit.',
  );
  String get conflictReapplyConfirm => _p(
    'سيُطبّق محتوى النسخة الأخرى كتعديل جديد ويُرسل إلى الأجهزة المرتبطة.',
    'The other version will be applied as a new edit and sent to linked devices.',
  );
  String get syncWorking => _p('جارٍ التنفيذ…', 'Working…');
  String get syncStatusPreparing =>
      _p('نجهّز بيانات المحل…', 'Preparing shop data…');
  String get syncStatusReceiving =>
      _p('نستلم بيانات المحل…', 'Receiving shop data…');
  String get syncStatusUnavailable =>
      _p('المزامنة غير متاحة حالياً', 'Sync is temporarily unavailable');
  String get syncCheckingSettings =>
      _p('نتحقق من إعدادات المزامنة…', 'Checking sync settings…');
}
