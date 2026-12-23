import '../sync/sync_gate.dart';
import 'app_localizations.dart';

/// Device sync strings (contract section 12). Plain words for shop owners:
/// no "replica", "epoch" or "vector". Listed in docs/WINDOWS_TERMINOLOGY.md.
extension SyncStrings on AppLocalizations {
  String _p(String ar, String en) => isArabic ? ar : en;

  // ------------------------------------------------------------- titles
  String get syncTitle => _p('ربط الأجهزة والمزامنة', 'Device linking and sync');
  String get syncSettingsEntry => _p('ربط هاتف بهذا الكمبيوتر', 'Link a phone to this PC');
  String get syncSettingsSubtitle => _p('فواتيرك وأصنافك على الهاتف والكمبيوتر معاً', 'Your invoices and items on phone and PC');
  String get linkDevice => _p('ربط جهاز', 'Link a device');
  String get syncNow => _p('مزامنة الآن', 'Sync now');
  String get linkedDevices => _p('الأجهزة المرتبطة', 'Linked devices');
  String get syncPause => _p('إيقاف مؤقت', 'Pause');
  String get syncResume => _p('استئناف المزامنة', 'Resume sync');
  String get syncLog => _p('سجل المزامنة', 'Sync log');
  String get syncConflicts => _p('مستندات عُدّلت على جهازين', 'Documents edited on two devices');

  // -------------------------------------------------------------- intro
  String get syncIntro => _p(
    'اربط الهاتف بهذا الكمبيوتر لتظهر نفس الفواتير والأصناف والعملاء على الجهازين. تعمل المزامنة عبر شبكة الواي فاي في المحل، وعبر الإنترنت عندما تكون بعيداً.',
    'Link the phone to this PC to see the same invoices, items and customers on both. Sync works over the shop Wi-Fi, and over the internet when you are away.',
  );
  String get syncStart => _p('تشغيل المزامنة وربط هاتف', 'Turn on sync and link a phone');
  String get syncStartNote => _p(
    'قبل البدء نحفظ نسخة احتياطية تلقائية من بياناتك. قد يستغرق التجهيز الأول دقائق إذا كانت بياناتك كثيرة.',
    'We save an automatic backup first. The first preparation may take a few minutes for a large database.',
  );
  String get syncPrivacy => _p(
    'بياناتك تُرسل مشفّرة بين أجهزتك فقط. خادم المهدي كلاود ينقل الرسائل المشفّرة ولا يستطيع قراءتها. لا تُرسل كلمات المرور ولا مفتاح الترخيص ولا إعدادات الطابعة.',
    'Your data travels encrypted between your own devices. The Elmahdi Cloud server passes the encrypted messages on and cannot read them. Passwords, the licence key and printer settings are never sent.',
  );
  String get syncFirstProgress => _p(
    'نجهّز بياناتك للمزامنة لأول مرة. اترك البرنامج مفتوحاً حتى يكتمل التجهيز، ثم تابع عملك.',
    'Preparing your data for the first sync. Keep the app open until it finishes; you can continue working afterwards.',
  );
  String get syncImportingNote => _p(
    'نستلم بيانات المحل من جهازك الآخر. احتفظنا بنسخة احتياطية من بيانات هذا الكمبيوتر قبل البدء.',
    'Receiving the shop data from your other device. A backup of this PC was saved first.',
  );

  // -------------------------------------------------------------- status
  String get syncStatusLocal => _p('متصل عبر الشبكة المحلية', 'Connected over local network');
  String get syncStatusInternet => _p('متصل عبر الإنترنت', 'Connected over the internet');
  String get syncStatusOffline => _p('غير متصل الآن', 'Offline');
  String get syncStatusPaused => _p('المزامنة متوقفة مؤقتاً', 'Sync paused');
  String get syncStatusSyncing => _p('المزامنة جارية…', 'Syncing…');
  String get syncStatusAttention => _p('المزامنة تحتاج إلى متابعة', 'Sync needs attention');
  String get syncNever => _p('لم تتم مزامنة بعد', 'Not synced yet');
  String syncLastAt(String when) => _p('آخر مزامنة: $when', 'Last sync: $when');
  String get syncWaitingPhone => _p(
    'لا يوجد هاتف متصل الآن. يتزامن الهاتف تلقائياً عند فتح ورقتك عليه.',
    'No phone connected now. The phone syncs automatically when Waraqatak is opened on it.',
  );

  String syncBlockText(SyncBlock b) => switch (b) {
    SyncBlock.none => '',
    SyncBlock.ownerOff => _p('المزامنة غير مفعّلة على هذا الكمبيوتر.', 'Sync is not turned on for this PC.'),
    SyncBlock.serviceOff => _p(
      'أوقفت الخدمة المزامنة مؤقتاً. يمكنك مواصلة العمل على هذا الكمبيوتر كالمعتاد، وبياناتك محفوظة، وستُستأنف المزامنة تلقائياً.',
      'The service has paused sync. Keep working as usual, nothing is lost, and sync resumes by itself.',
    ),
    SyncBlock.updateRequired => _p(
      'حدّث ورقتك إلى آخر إصدار لتعود المزامنة. بياناتك محفوظة.',
      'Update Waraqatak to the latest version to sync again. Your data is safe.',
    ),
    SyncBlock.licenceNeeded => _p(
      'تتطلب المزامنة ترخيصاً سارياً أو فترة تجريبية سارية.',
      'Sync needs an active licence or trial.',
    ),
    SyncBlock.licenceNeedsInternet => _p(
      'نحتاج الاتصال بالإنترنت مرة واحدة للتحقق من الترخيص قبل المزامنة. اتصل بالإنترنت ثم أغلق ورقتك وافتحه من جديد ليتحقق من الترخيص.',
      'Connect to the internet once to confirm your licence: connect, then close and reopen Waraqatak.',
    ),
    SyncBlock.paused => _p('أوقفت المزامنة مؤقتاً. انقر «استئناف المزامنة» متى شئت.', 'You paused sync. Press "Resume sync" any time.'),
  };

  /// Plain words for an error code (contract 8.6 and section 12).
  String syncErrorText(String code) => switch (code) {
    'clock_skew' => _p('تاريخ أو وقت الكمبيوتر غير صحيح. صحّح التاريخ والوقت والمنطقة الزمنية ثم أعد المحاولة.', 'The PC date or time is wrong. Fix date, time and time zone, then retry.'),
    'protocol_mismatch' || 'schema_mismatch' => _p('أحد الجهازين يحتاج تحديث ورقتك إلى آخر إصدار.', 'One of the devices needs the latest Waraqatak update.'),
    'sync_disabled' || 'relay_disabled' => _p('أوقفت الخدمة المزامنة عبر الإنترنت مؤقتاً. المزامنة عبر الواي فاي تعمل إن كانت متاحة.', 'Internet sync is paused by the service. Wi-Fi sync still works when available.'),
    'licence_required' || 'hello_required' => _p('تعذّر التحقق من الترخيص. اتصل بالإنترنت وتأكّد من أن ترخيصك ساري المفعول، ثم أعد المحاولة.', 'The licence could not be confirmed. Connect to the internet, check your licence, then retry.'),
    'device_revoked' => _p('أُلغي ربط هذا الجهاز. بياناتك باقية عليه، ويمكنك ربطه من جديد.', 'This device was unlinked. Its data stays here and you can link it again.'),
    'unknown_device' => _p('الخادم لا يعرف هذا الجهاز بعد. افتح ورقتك على الهاتف الذي ربطته ليكمل التسجيل.', 'The server does not know this device yet. Open Waraqatak on the linking phone to finish.'),
    'device_cap' => _p('وصلت للحد الأقصى: كمبيوتر واحد وثلاثة هواتف. ألغِ ربط جهاز قديم أولاً.', 'Device limit reached: one PC and three mobile devices. Unlink an old device first.'),
    'qr_expired' => _p('انتهت صلاحية الرمز. انقر «رمز جديد» وامسحه خلال دقيقتين.', 'The code expired. Press "New code" and scan within two minutes.'),
    'qr_used' => _p('هذا الرمز استُخدم من قبل. انقر «رمز جديد».', 'This code was already used. Press "New code".'),
    'qr_invalid' => _p('نص الربط غير صحيح. انسخه من الهاتف كاملاً كما هو.', 'The link text is not valid. Copy it completely from the phone.'),
    'pairing_rejected' => _p('لم يتم الربط. أعد المحاولة برمز جديد.', 'Linking did not complete. Try again with a new code.'),
    'transport' || 'rate_limited' || 'busy' => _p('لا يوجد اتصال الآن. سنعيد المحاولة تلقائياً ولن تفقد شيئاً.', 'No connection right now. We retry automatically and nothing is lost.'),
    'cursor_expired' || 'snapshot_unavailable' || 'snapshot_key_missing' => _p('مضت مدة طويلة على آخر مزامنة لهذا الجهاز. ننتظر نسخة حديثة من جهازك الآخر؛ افتح ورقتك عليه.', 'This device was away a long time. Waiting for a fresh copy from your other device; open Waraqatak there.'),
    'group_quota' => _p('مساحة المزامنة على الخادم ممتلئة. تواصل مع الدعم.', 'The sync space on the server is full. Contact support.'),
    // A record, a copy of the data or a request above a size limit: not a
    // full server. Usually fixed by an update; nothing is lost.
    'too_large' => _p('بعض البيانات أكبر من الحجم المسموح للمزامنة، فبقيت على هذا الجهاز ولم تُفقد. حدّث التطبيق على الجهازين ثم أعد المحاولة.', 'Some data is larger than sync allows, so it stayed on this device and nothing was lost. Update the app on both devices, then try again.'),
    'verify_failed' => _p('وجدنا اختلافاً بين الأجهزة. لم نطبّق هذه التغييرات، وبقيت بياناتك كما هي. تواصل مع الدعم.', 'A difference between devices was found. Nothing was changed. Contact support.'),
    'needs_snapshot' => _p('ننتظر بيانات المحل من جهازك الآخر بعد الاستعادة.', 'Waiting for the shop data from your other device after the restore.'),
    'paid_mismatch' => _p('في بعض الفواتير يختلف المبلغ المدفوع عن مجموع الدفعات المسجّلة. افتح «فحص قاعدة البيانات» وأصلحها ثم شغّل المزامنة.', 'Some invoices have a paid amount that does not match their payments. Repair them in Database check first.'),
    'lan_bind_failed' => _p('تعذّر فتح منفذ الشبكة المحلية. افتح «مساعدة جدار الحماية» أو استخدم المزامنة عبر الإنترنت.', 'The local network port could not be opened. Open the firewall help or use internet sync.'),
    'leave_offline' => _p('ألغيت المزامنة على هذا الكمبيوتر دون اتصال. سيُبلَّغ الجهاز الآخر عند الاتصال.', 'Sync was turned off on this PC while offline. The other device is told when online.'),
    'seal_before_restore' => _p('حُفظت تغييراتك غير المرسلة قبل الاستعادة لتُرسل لاحقاً.', 'Your unsent changes were kept before the restore and will be sent later.'),
    'no_safety_backup' => _p('لا توجد نسخة احتياطية حُفظت قبل بدء المزامنة.', 'No backup from before sync is available.'),
    'secret_storage' => _p('تعذّر حفظ مفاتيح الأمان في ويندوز. أعد تشغيل الكمبيوتر ثم حاول مرة أخرى.', 'Windows could not store the security keys. Restart the PC and try again.'),
    'code_invalid' => _p('الرمز غير مكتمل أو غير صحيح. اكتب الخانات العشر كما تظهر على الهاتف.', 'The code is incomplete or wrong. Type the 10 characters as shown on the phone.'),
    'code_not_found' => _p('لم نجد هذا الرمز. تأكد منه، أو انقر «رمز جديد» على الهاتف؛ الرمز صالح لدقيقتين ولمرة واحدة.', 'This code was not found. Check it, or press "New code" on the phone; a code works for 2 minutes and once.'),
    _ => _p('تعذّرت المزامنة الآن. سنعيد المحاولة تلقائياً، وبياناتك محفوظة.', 'Sync failed for now. We retry automatically and your data is safe.'),
  };

  // ------------------------------------------------------------- linking
  String get linkStep1 => _p('١. على الهاتف افتح ورقتك ← الإعدادات ← ربط جهاز.', '1. On the phone open Waraqatak, Settings, Link a device.');
  String get linkStep2 => _p('٢. امسح هذا الرمز بالهاتف.', '2. Scan this code with the phone.');
  String get linkStep3 => _p('٣. تأكد أن الرقم المكوّن من ٦ خانات هو نفسه على الجهازين ثم انقر «موافقة».', '3. Check both screens show the same 6 digits, then press Approve.');
  String linkExpiresIn(int seconds) => _p('يبقى على انتهاء الرمز: $seconds ث', 'Code expires in $seconds s');
  String get linkNewCode => _p('رمز جديد', 'New code');
  String get linkCodeExpired => _p('انتهت صلاحية الرمز.', 'The code expired.');
  String get linkWaitingScan => _p('في انتظار مسح الرمز…', 'Waiting for the scan…');
  String linkRequestFrom(String name, String platform) => _p('يطلب الربط: $name ($platform)', 'Link request: $name ($platform)');
  String get linkCompare => _p('هل يظهر نفس الرقم على شاشة الهاتف؟', 'Does the phone show the same number?');
  String get linkApprove => _p('موافقة، الرقم نفسه', 'Approve, same number');
  String get linkReject => _p('رفض', 'Reject');
  String get linkApproved => _p('تم الربط. سيستلم الهاتف بيانات المحل الآن.', 'Linked. The phone now receives the shop data.');
  String get linkApprovedCheck => _p(
    'إذا ظهر على الهاتف رقم مختلف عن الرقم أعلاه فألغِ ربط هذا الجهاز فوراً.',
    'If the phone shows a different number than above, unlink that device now.',
  );
  String get linkUnlinkNow => _p('إلغاء ربط هذا الجهاز الآن', 'Unlink this device now');
  String get linkRejected => _p('رُفض الطلب. لم يُربط أي جهاز.', 'Request rejected. Nothing was linked.');
  String get linkCopyText => _p('نسخ نص الربط', 'Copy link text');
  String get platformPhone => _p('هاتف', 'Phone');
  String get platformWindows => _p('كمبيوتر ويندوز', 'Windows PC');

  // ------------------------------------------------------------ joining
  String get importFromPhone => _p('استيراد بياناتي من الهاتف', 'Import my data from the phone');
  String get joinTitle => _p('ربط هذا الكمبيوتر بالهاتف', 'Link this PC to the phone');
  String get joinStep1 => _p(
    '١. على الهاتف افتح ورقتك ← ربط الأجهزة ← «ربط كمبيوتر بهذا الهاتف».',
    '1. On the phone open Waraqatak, Device linking, "Link a PC to this phone".',
  );
  String get joinStep2 => _p(
    '٢. على الهاتف انقر «مسح رمز الكمبيوتر» وامسح الرمز الظاهر هنا، أو اكتب هنا الرمز القصير الظاهر على الهاتف.',
    '2. On the phone press "Scan the PC code" and scan the code shown here, or type here the short code shown on the phone.',
  );
  String get joinStep3 => _p('٣. وافق على الهاتف، ثم تأكد أن الرقم نفسه على الجهازين.', '3. Approve on the phone, then check both show the same number.');
  String get joinScanTitle => _p('امسح هذا الرمز بالهاتف', 'Scan this code with the phone');
  String get joinScanSteps => _p('على الهاتف: «ربط كمبيوتر بهذا الهاتف» ← «مسح رمز الكمبيوتر».', 'On the phone: "Link a PC to this phone", then "Scan the PC code".');
  String get joinScanRenews => _p('يتجدد الرمز تلقائياً ولا يحتوي على أي من بياناتك. ننتقل للخطوة التالية بمجرد أن يمسحه الهاتف.', 'The code renews by itself and holds none of your data. We move on as soon as the phone scans it.');
  String get joinScanSemantics => _p('رمز يمسحه الهاتف لإرسال الربط إلى هذا الكمبيوتر.', 'Code the phone scans to send the link to this PC.');
  String get joinCodeTitle => _p('أو اكتب الرمز الظاهر على الهاتف', 'Or type the code shown on the phone');
  String get joinCodeNote => _p('١٠ خانات مثل 7K4Q-M9XA-2C. لا يهم حجم الحروف ولا المسافات.', '10 characters like 7K4Q-M9XA-2C. Case and spaces do not matter.');
  String get joinPasteTitle => _p('طريقة أخرى: لصق نص الربط', 'Another way: paste the link text');
  String get joinField => _p('نص الربط من الهاتف', 'Link text from the phone');
  String get joinContinue => _p('متابعة', 'Continue');
  String get joinWaiting => _p('أرسلنا الطلب. وافق عليه الآن على الهاتف…', 'Request sent. Approve it on the phone now…');
  String get joinCompare => _p('هل يظهر هذا الرقم على شاشة الهاتف؟', 'Does the phone show this number?');
  String get joinConfirm => _p('نعم، الرقم نفسه', 'Yes, same number');
  String get joinMismatch => _p('لا، الرقم مختلف', 'No, different number');
  String get joinReplaceNote => _p(
    'سنحفظ نسخة احتياطية من بيانات الكمبيوتر أولاً، ثم تحلّ بيانات المحل الواردة من الهاتف محلّ البيانات الحالية على الكمبيوتر.',
    'We back up this PC first, then replace its data with the shop data from the phone.',
  );
  String get joinDone => _p('تم الربط واستلام البيانات.', 'Linked and data received.');
  String get joinNeedsLicence => _p(
    'فعّل البرنامج أو ابدأ التجربة أولاً، ثم افتح الإعدادات ← ربط هاتف بهذا الكمبيوتر.',
    'Activate or start the trial first, then open Settings, Link a phone to this PC.',
  );
  String get joinNeedsInternet => _p(
    'ربط الكمبيوتر بهاتف يحتاج الإنترنت مرة واحدة على الجهازين.',
    'Linking this PC to a phone needs the internet once on both devices.',
  );

  // ------------------------------------------------------------ devices
  String get thisDevice => _p('هذا الجهاز', 'This device');
  String get adminBadge => _p('الجهاز الرئيسي', 'Main device');
  String get deviceRemoved => _p('أُلغي ربطه', 'Unlinked');
  String get unlinkDevice => _p('إلغاء الربط', 'Unlink');
  String unlinkConfirmTitle(String name) => _p('إلغاء ربط «$name»؟', 'Unlink "$name"?');
  String get unlinkExplain => _p(
    'بعد الإلغاء لن يستلم هذا الجهاز أي تغيير جديد، ولن تُقبل منه تغييرات جديدة. البيانات الموجودة عليه حالياً تبقى عليه. إن كان الجهاز مفقوداً فهذا هو الإجراء الصحيح. لا يُحذف شيء من هذا الكمبيوتر.',
    'After unlinking, this device receives no new changes and its new changes are refused. Data already on it stays there. For a lost device this is the right step. Nothing is deleted from this PC.',
  );
  String get leaveGroup => _p('إيقاف المزامنة على هذا الكمبيوتر', 'Stop sync on this PC');
  String get leaveExplain => _p(
    'يخرج هذا الكمبيوتر من المزامنة. تبقى كل بياناتك عليه ويمكنك ربطه من جديد لاحقاً.',
    'This PC leaves sync. All its data stays and you can link it again later.',
  );

  // ----------------------------------------------------------- conflicts
  String get conflictsEmpty => _p('لا توجد تعارضات.', 'No conflicts.');
  String get conflictsExplain => _p(
    'عُدّل المستند نفسه على جهازين قبل أن يتزامنا. احتفظنا بالنسختين: المعروضة الآن هي الأحدث، والأخرى محفوظة هنا. لا ندمج المبالغ تلقائياً.',
    'The same document was edited on two devices before they synced. Both versions are kept: the newest is shown, the other is here. Amounts are never merged automatically.',
  );
  String conflictDocument(String number) => _p('المستند $number', 'Document $number');
  String get conflictKeep => _p('إبقاء النسخة الحالية', 'Keep current');
  String get conflictReapply => _p('اعتماد النسخة الأخرى كتعديل جديد', 'Re-apply the other copy as a new edit');
  String get conflictKindEdit => _p('عُدّل على جهازين', 'Edited on two devices');
  String get conflictKindAfterDelete => _p('عُدّل بعد حذفه', 'Edited after it was deleted');
  String get conflictKindNumber => _p('رقم مكرر بين جهازين', 'Same number on two devices');
  String get conflictKindClosed => _p('مستند داخل فترة مقفلة', 'Document in a closed period');
  String get conflictKindOther => _p('تغيير لم يُطبّق', 'Change not applied');

  // ---------------------------------------------------- safety, firewall
  String get rollbackTitle => _p('استعادة النسخة الاحتياطية السابقة للمزامنة', 'Go back to the copy before sync');
  String get rollbackExplain => _p(
    'يخرج هذا الكمبيوتر من المزامنة ويستعيد النسخة الاحتياطية المحفوظة قبل أول مزامنة. التغييرات التي وصلت من الأجهزة الأخرى تبقى عليها.',
    'This PC leaves sync and restores the backup saved before the first sync. Changes from other devices stay on them.',
  );
  String get firewallTitle => _p('إذا لم يجد الهاتف الكمبيوتر', 'If the phone cannot find the PC');
  String get firewallSteps => _p(
    'عند أول تشغيل للمزامنة يسأل ويندوز: «هل تسمح لتطبيق ورقتك بالوصول إلى الشبكة؟». اختر «شبكات خاصة» وانقر «السماح بالوصول». '
        'إذا نقرت «إلغاء» بالخطأ: افتح «جدار حماية Windows Defender» ← «السماح لتطبيق عبر جدار الحماية» ← فعّل «ورقتك» في عمود «خاص». '
        'تأكد أن الهاتف والكمبيوتر على نفس شبكة الواي فاي، وأن شبكة الكمبيوتر مضبوطة كـ«خاصة». إن لم ينجح ذلك ستعمل المزامنة عبر الإنترنت.',
    'The first time, Windows asks whether Waraqatak may access the network. Choose "Private networks" and press "Allow access". '
        'If you pressed Cancel: open Windows Defender Firewall, "Allow an app through firewall", and tick Waraqatak under "Private". '
        'Make sure phone and PC are on the same Wi-Fi and the PC network is set to Private. Otherwise sync uses the internet.',
  );
  String get firewallAdvanced => _p(
    'للفني فقط: افتح موجه الأوامر كمسؤول والصق هذا الأمر (يسمح بمنفذ المزامنة على الشبكات الخاصة فقط):',
    'Technicians only: open Command Prompt as administrator and paste this command (allows the sync port on private networks only):',
  );
  String get copyCommand => _p('نسخ الأمر', 'Copy command');
  String get copied => _p('تم النسخ', 'Copied');
  String get adminOnlyReadOnly => _p(
    'هذه الصفحة للعرض فقط على هذا الجهاز. تُعدّل من الجهاز الرئيسي المرتبط حتى لا تتكرر القيود.',
    'This page is read-only on this device. Edit it on the main linked device so entries are not posted twice.',
  );
  String get syncPausedBanner => _p('المزامنة متوقفة مؤقتاً على هذا الكمبيوتر.', 'Sync is paused on this PC.');
  String get syncRestoreBanner => _p(
    'بعد الاستعادة ننتظر بيانات المحل من جهازك الآخر. انقر «مزامنة الآن» قبل إضافة فواتير جديدة.',
    'After the restore we wait for the shop data from your other device. Press "Sync now" before adding new invoices.',
  );

  // ------------------------------------------------------- diagnostics
  String get diagTitle => _p('تشخيص المزامنة', 'Sync diagnostics');
  String get diagEntry => _p('تقرير تشخيص المزامنة', 'Sync diagnostics report');
  String get diagIntro => _p(
    'تقرير نصي يساعد الدعم الفني على فهم مشكلة المزامنة. لا يحتوي على مفاتيح أو كلمات مرور أو مفتاح الترخيص أو أسماء العملاء أو المبالغ أو محتوى المستندات.',
    'A plain-text report that helps support understand a sync problem. It contains no keys, passwords, licence key, customer names, amounts or document contents.',
  );
  String get diagCopy => _p('نسخ التقرير', 'Copy report');
  String get diagSave => _p('حفظ التقرير', 'Save report');
  String get diagCopied => _p('تم نسخ التقرير.', 'Report copied.');
  String get diagSaved => _p('تم حفظ التقرير.', 'Report saved.');
  String get diagFailed => _p('تعذّر إعداد التقرير. أعد المحاولة.', 'The report could not be prepared. Try again.');
}
