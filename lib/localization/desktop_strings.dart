import 'app_localizations.dart';

/// Desktop shell and component strings (UX-2). Plain words for shop owners
/// and accountants; desktop wording only ("انقر", never touch gestures).
/// Every entry is listed in docs/WINDOWS_TERMINOLOGY.md.
extension DesktopStrings on AppLocalizations {
  String _p(String ar, String en) => isArabic ? ar : en;

  // ------------------------------------------------------------ sidebar
  String get navSales => _p('المبيعات', 'Sales');
  String get navPurchases => _p('المشتريات', 'Purchases');
  String get navStock => _p('المخزون', 'Stock');
  String get navParties => _p('العملاء والموردون', 'Customers and suppliers');
  String get navAccounting => _p('المحاسبة', 'Accounting');
  String get navReports => _p('التقارير', 'Reports');
  String get navSystem => _p('الإعدادات والنظام', 'Settings and system');
  String get navCollapse => _p('تصغير القائمة الجانبية', 'Collapse sidebar');
  String get navExpand => _p('توسيع القائمة الجانبية', 'Expand sidebar');
  String get navDocumentsAll => _p('كل المستندات', 'All documents');
  String get navSuppliers => _p('الموردون', 'Suppliers');

  // ------------------------------------------------------------ top bar
  String get searchOrJump =>
      _p('ابحث أو انتقل إلى نافذة…', 'Search or jump to a window…');
  String get newMenu => _p('جديد', 'New');
  String get newMenuTooltip =>
      _p('إنشاء مستند جديد (Ctrl+N)', 'Create a new document (Ctrl+N)');
  String get shiftOpen => _p('الوردية مفتوحة', 'Shift open');
  String get shiftClosed => _p('لا توجد وردية مفتوحة', 'No open shift');
  String get singleUser => _p('المالك', 'Owner');

  // ---------------------------------------------------- command palette
  String get paletteHint => _p(
    'اكتب اسم نافذة أو مستند أو إجراء',
    'Type a window, document or action',
  );
  String get paletteGroupGo => _p('انتقال', 'Go to');
  String get paletteGroupCreate => _p('إنشاء', 'Create');
  String get paletteGroupSearch => _p('بحث', 'Search');
  String get paletteRecent => _p('فُتح مؤخراً', 'Recent');
  String get paletteStatement => _p('كشف حساب', 'Statement');
  String get calculator => _p('الآلة الحاسبة', 'Calculator');
  String get calcHint =>
      _p('اكتب عملية مثل 1250*3+40', 'Type a sum such as 1250*3+40');
  String get calcCopy => _p('نسخ النتيجة', 'Copy result');
  String get calcCopied => _p('تم نسخ النتيجة.', 'Result copied.');
  String get calcInvalid => _p('عملية غير صحيحة', 'Not a valid sum');
  String get backupNow => _p('نسخ احتياطي الآن', 'Back up now');
  String get backupRunning => _p('جارٍ النسخ الاحتياطي…', 'Backing up…');
  String get backupDone => _p('تم حفظ النسخة الاحتياطية.', 'Backup saved.');
  String get backupFailedToast => _p(
    'تعذّر النسخ الاحتياطي. افتح الإعدادات للتحقق من مجلد النسخ.',
    'Backup failed. Open Settings to check the backup folder.',
  );
  String get backupSetupFirst => _p(
    'اختر مجلد النسخ الاحتياطي التلقائي من الإعدادات أولاً.',
    'Choose the automatic backup folder in Settings first.',
  );
  String backupLast(String when) => _p('آخر نسخة: $when', 'Last backup: $when');
  String get backupNever => _p('لا توجد نسخة احتياطية بعد', 'No backup yet');
  String get paletteNoResults =>
      _p('لا توجد نتائج مطابقة', 'No matching results');
  String paletteSearchIn(String where) =>
      _p('ابحث في $where', 'Search in $where');
  String get paletteFooter => _p(
    'الأسهم للتنقل · Enter للفتح · Esc للإغلاق',
    'Arrows to move · Enter to open · Esc to close',
  );

  // ------------------------------------------------------ shortcut sheet
  String get keysTitle => _p('اختصارات لوحة المفاتيح', 'Keyboard shortcuts');
  String get keysGeneral => _p('عام', 'General');
  String get keysEditor => _p('نافذة المستند', 'Document window');
  String get keysLists => _p('القوائم والجداول', 'Lists and tables');
  String get keyPalette => _p('البحث والانتقال السريع', 'Search and jump');
  String get keyNewMenu => _p('قائمة مستند جديد', 'New document menu');
  String get keySections =>
      _p('الانتقال بين الأقسام الرئيسية', 'Switch main sections');
  String get keyBack => _p(
    'إغلاق النافذة الحالية أو الرجوع',
    'Close the current window or go back',
  );
  String get keyAddLine => _p('إضافة سطر', 'Add a line');
  String get keyRemoveLine => _p('حذف السطر الحالي', 'Remove the current line');
  String get keyNextCell => _p('الخانة التالية', 'Next cell');
  String get keySaveDoc => _p('حفظ المستند', 'Save the document');
  String get keyOpenRow => _p('فتح الصف المحدد', 'Open the selected row');
  String get keyRowMenu =>
      _p('قائمة الصف (زر الفأرة الأيمن)', 'Row menu (right mouse button)');
  String get keySelectRow =>
      _p('تحديد الصف أو إلغاء تحديده', 'Select or unselect the row');
  String get keySelectAll => _p('تحديد كل الصفوف', 'Select all rows');
  String get keyCopyRows => _p('نسخ الصفوف المحددة', 'Copy the selected rows');
  String get keyToggleSidebar =>
      _p('إظهار أو تصغير القائمة الجانبية', 'Show or collapse the sidebar');

  // ---------------------------------------------------------- data table
  String selectedRows(int n) => _p('تم تحديد $n', '$n selected');
  String rowsTotal(int n) => _p('$n صف', '$n rows');
  String get copyRows => _p('نسخ الصفوف', 'Copy rows');
  String get rowsCopied => _p(
    'تم نسخ الصفوف. يمكنك لصقها في Excel.',
    'Rows copied. You can paste them into Excel.',
  );
  String get exportCsvTable =>
      _p('تصدير الجدول CSV (Excel)', 'Export table to CSV (Excel)');
  String get clearSelection => _p('إلغاء التحديد', 'Clear selection');
  String get selectAllRows => _p('تحديد الكل', 'Select all');
  String get densityLabel => _p('كثافة الصفوف', 'Row density');
  String get densityComfortable => _p('مريحة', 'Comfortable');
  String get densityCompact => _p('مضغوطة', 'Compact');
  String get rowMenu => _p('خيارات الصف', 'Row options');
  String get syncConflictMark =>
      _p('عُدّل على جهازين', 'Edited on two devices');
  String get syncConflictMarkHint => _p(
    'عُدّل هذا المستند على جهازين في نفس الوقت. راجعه من نافذة ربط الأجهزة.',
    'This document was edited on two devices at once. Review it in the device linking window.',
  );
  String get resetColumns => _p('إعادة عرض الأعمدة', 'Reset column widths');

  // ----------------------------------------------------------- dashboard
  String get todaySales => _p('مبيعات اليوم', "Today's sales");
  String get quickActions => _p('إجراءات سريعة', 'Quick actions');
  String get syncCardTitle => _p('ربط الأجهزة', 'Linked devices');
  String get syncCardOff => _p(
    'هذا الكمبيوتر غير مرتبط بأجهزة أخرى.',
    'This PC is not linked to other devices.',
  );
  String get syncCardOpen => _p('فتح ربط الأجهزة', 'Open device linking');
  String get stockCardTitle => _p('حالة المخزون', 'Stock status');
  String get dashboardPeriod => _p('الفترة', 'Period');

  // -------------------------------------------------------------- editor
  String get pasteTitle => _p('لصق أسطر من Excel', 'Paste lines from Excel');
  String get pasteExplain => _p(
    'حدد ما يمثله كل عمود. يُبحث عن الصنف بالباركود أو الرمز أو الاسم.',
    'Choose what each column holds. Items are found by barcode, code or name.',
  );
  String get pasteHeaderRow => _p('الصف الأول عناوين', 'First row is headers');
  String get pasteIgnore => _p('تجاهل', 'Ignore');
  String get pasteItem => _p('الصنف (رمز أو اسم)', 'Item (code or name)');
  String get pasteQuantity => _p('الكمية', 'Quantity');
  String get pastePrice => _p('السعر', 'Price');
  String pasteAdd(int n) => _p('إضافة $n سطر', 'Add $n lines');
  String pasteAdded(int n) => _p('أُضيف $n سطر.', '$n lines added.');
  String pasteUnmatched(int n) => _p(
    '$n سطر لم يُعثر على صنفه ولم يُضف.',
    '$n rows matched no item and were not added.',
  );
  String get pasteButton => _p('لصق من Excel', 'Paste from Excel');
  String get expectedNumber => _p('الرقم المتوقع', 'Expected number');
  String get numberOnSave =>
      _p('يُثبَّت الرقم عند الحفظ', 'The number is fixed when you save');
  String get editorLines => _p('الأسطر', 'Lines');
  String get editorSummary => _p('الإجمالي والدفع', 'Totals and payment');
  String get lineNo => _p('م', '#');

  // ------------------------------------------------------------- tabs
  String get tabWorkspace => _p('مساحة العمل', 'Workspace');
  String get tabUnsaved => _p('تغييرات لم تُحفظ', 'Unsaved changes');
  String get tabClose => _p('إغلاق التبويب', 'Close tab');
  String get tabCloseTitle => _p('إغلاق دون حفظ؟', 'Close without saving?');
  String get tabCloseMessage => _p(
    'في هذا المستند تغييرات لم تُحفظ وستضيع إذا أغلقته.',
    'This document has changes that are not saved and will be lost.',
  );
  String get tabCloseConfirm => _p('إغلاق دون حفظ', 'Close without saving');

  // ------------------------------------------- closing the app (like Office)
  String get exitProgress => _p('جارٍ إنهاء العمل…', 'Finishing up…');
  String get exitBusy => _p(
    'هناك عملية جارية. انتظر اكتمالها ثم أعد محاولة الإغلاق.',
    'An operation is in progress. Try closing again when it finishes.',
  );
  String get exitFailed => _p(
    'تعذّر إغلاق ورقتك. راجع عملك ثم حاول مرة أخرى.',
    'Could not close Waraqatak. Check your work and try again.',
  );
  String get exitBackupIncomplete => _p(
    'لم يكتمل النسخ الاحتياطي',
    'Backup incomplete',
  );
  String get exitWithoutBackup => _p(
    'الخروج دون نسخة جديدة',
    'Exit without a new backup',
  );
  String get exitUnsavedTitle =>
      _p('لديك عمل غير محفوظ', 'You have unsaved work');
  String exitUnsavedMessage(String documents) => _p(
    'لم تُحفظ هذه المستندات بعد:\n$documents\n\nإذا خرجت الآن فستضيع التغييرات.',
    'These documents are not saved yet:\n$documents\n\nIf you exit now, the changes will be lost.',
  );
  String get exitBackToWork => _p('العودة إلى العمل', 'Back to my work');
  String get exitWithoutSaving => _p('الخروج دون حفظ', 'Exit without saving');
  String get keysCashier =>
      _p('البيع السريع (وضع الكاشير)', 'Quick sale (cashier mode)');
  String get keyQtyPlusMinus => _p(
    'زيادة أو إنقاص كمية آخر صنف',
    'Raise or lower the last item quantity',
  );
  String get keyCustomer => _p('اختيار العميل', 'Choose the customer');
  String get keyReceived => _p('المبلغ المستلم', 'Amount received');
  String get keyCompleteSale => _p('إتمام البيع', 'Complete the sale');
  String get keyNextTab => _p('التبويب التالي / السابق', 'Next / previous tab');

  // ------------------------------------------------------------ settings
  String get settingsSearch => _p('ابحث في الإعدادات', 'Search settings');
  String get settingsNoMatch =>
      _p('لا يوجد إعداد بهذا الاسم', 'No setting with that name');
  String get settingsAll => _p('كل الإعدادات', 'All settings');

  // ---------------------------------------------------------- components
  String get undo => _p('تراجع', 'Undo');
  String get retry => _p('إعادة المحاولة', 'Retry');
  String get dropFileHere => _p('أفلت الملف هنا', 'Drop the file here');
  String get details => _p('التفاصيل', 'Details');
  String get closePanel => _p('إغلاق اللوحة', 'Close panel');

  // ------------------------------------------------------- UX-3 additions
  String get openInNewTab => _p('فتح في تبويب جديد', 'Open in a new tab');
  String copyValueOf(String what) => _p('نسخ «$what»', 'Copy "$what"');
  String get valueCopied => _p('تم النسخ.', 'Copied.');
  String get navAutoWidth =>
      _p('تلقائي حسب عرض النافذة', 'Automatic by window width');
  String get navShowSection => _p('إظهار عناصر القسم', 'Show section items');
  String get navHideSection => _p('إخفاء عناصر القسم', 'Hide section items');
  String get syncNeedsAttentionShort =>
      _p('المزامنة تحتاج إلى متابعة', 'Sync: needs attention');
  String get licenceNeedsCheck =>
      _p('تعذّر التحقق من الترخيص', 'Licence not verified');
  String get rptChartNeedsRoom => _p(
    'زِد ارتفاع النافذة لعرض الرسم البياني، أو أخفِ الرسم.',
    'The chart needs a taller window. Enlarge the window or hide the chart.',
  );
  String get displayTitle => _p('العرض', 'Display');
  String get displayUiSize => _p('حجم الواجهة', 'Interface size');
  String get displayUiSizeHint => _p(
    'يكبّر أو يصغّر كل شيء في النافذة. الاختصارات: Ctrl+= و Ctrl+- و Ctrl+0.',
    'Makes everything in the window larger or smaller. Shortcuts: Ctrl+=, Ctrl+- and Ctrl+0.',
  );
  String get displayTextSize => _p('حجم الخط', 'Text size');
  String get displayTextSmall => _p('صغير', 'Small');
  String get displayTextNormal => _p('عادي', 'Normal');
  String get displayTextLarge => _p('كبير', 'Large');
  String get displayTextLarger => _p('كبير جداً', 'Larger');
  String get displayFont => _p('نوع الخط', 'Font');
  String get displayFontTajawal => _p('تجوّل (الافتراضي)', 'Tajawal (default)');
  String get displayFontSystem =>
      _p('خط ويندوز (Segoe UI)', 'Windows font (Segoe UI)');
  String get displayPreview => _p(
    'معاينة: فاتورة INV-00042 بمبلغ 12,500.00',
    'Preview: invoice INV-00042, 12,500.00',
  );
  String get displayReset =>
      _p('استعادة الإعدادات الافتراضية', 'Restore defaults');
  String get keyZoomIn =>
      _p('تكبير الواجهة أو تصغيرها', 'Larger or smaller interface');
  String get keyZoomReset =>
      _p('حجم الواجهة الافتراضي', 'Default interface size');
  String get densityTitle => _p('كثافة العرض', 'Display density');
  String get densityAuto =>
      _p('تلقائية حسب حجم النافذة', 'Automatic by window size');
  String get densityComfortableMode => _p('مريحة', 'Comfortable');
  String get densityCompactMode => _p('مضغوطة', 'Compact');
  String get densityHint => _p(
    'يعرض الوضع المضغوط صفوفاً وعناصر أكثر على الشاشات الصغيرة.',
    'Compact fits more rows and items on small screens.',
  );
}
