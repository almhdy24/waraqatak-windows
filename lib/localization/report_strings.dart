import 'app_localizations.dart';

/// Desktop report module strings (UX-2 reports). Listed in
/// docs/WINDOWS_TERMINOLOGY.md.
extension ReportStrings on AppLocalizations {
  String _p(String ar, String en) => isArabic ? ar : en;

  // Report center
  String get rptCenter => _p('مركز التقارير', 'Report center');
  String get rptCenterHint =>
      _p('ابحث عن تقرير بالاسم', 'Search reports by name');
  String get rptFavorites => _p('المفضلة', 'Favourites');
  String get rptRecent => _p('فُتحت مؤخراً', 'Recently opened');
  String get rptPin => _p('إضافة إلى المفضلة', 'Add to favourites');
  String get rptUnpin => _p('إزالة من المفضلة', 'Remove from favourites');
  String get rptNoMatch =>
      _p('لا يوجد تقرير بهذا الاسم', 'No report with that name');
  String get rptDesktopLayout => _p('عرض مكتبي', 'Desktop view');
  String get catSales => _p('المبيعات', 'Sales');
  String get catPurchases => _p('المشتريات', 'Purchases');
  String get catParties => _p('العملاء والموردون', 'Customers and suppliers');
  String get catStock => _p('المخزون', 'Stock');
  String get catAccounting => _p('المحاسبة', 'Accounting');
  String get catCash => _p('النقدية والورديات', 'Cash and shifts');
  String get catTax => _p('الضرائب', 'Tax');

  // Parameter bar
  String get rptThisQuarter => _p('هذا الربع', 'This quarter');
  String get rptFrom => _p('من', 'From');
  String get rptTo => _p('إلى', 'To');
  String get rptAsOf => _p('حتى تاريخ', 'As of');
  String get rptRun => _p('عرض', 'Run');
  String get rptRefresh => _p('تحديث', 'Refresh');
  String get rptReset => _p('إعادة ضبط', 'Reset');
  String get rptAutoRun => _p('عرض تلقائي عند التغيير', 'Run on change');
  String get rptAll => _p('الكل', 'All');
  String get rptChooseFirst => _p(
    'اختر قيمة لهذا الحقل ثم انقر «عرض».',
    'Choose a value, then click Run.',
  );

  // Table and tools
  String get rptGroupBy => _p('تجميع حسب', 'Group by');
  String get rptNoGrouping => _p('بدون تجميع', 'No grouping');
  String get rptColumns => _p('الأعمدة', 'Columns');
  String get rptMoveStart => _p('نقل العمود للأمام', 'Move column earlier');
  String get rptMoveEnd => _p('نقل العمود للخلف', 'Move column later');
  String get rptHideColumn => _p('إخفاء العمود', 'Hide column');
  String get rptGrandTotal => _p('الإجمالي العام', 'Grand total');
  String get rptSubtotal => _p('إجمالي المجموعة', 'Group total');
  String get rptOpening => _p('الرصيد الافتتاحي', 'Opening balance');
  String get rptClosing => _p('الرصيد الختامي', 'Closing balance');
  String get rptChart => _p('رسم بياني', 'Chart');
  String get rptCompare =>
      _p('مقارنة بالفترة السابقة', 'Compare with previous period');
  String get rptCopyCell => _p('نسخ الخلية', 'Copy cell');
  String get rptCopyRow => _p('نسخ الصف', 'Copy row');
  String get rptOpen => _p('فتح', 'Open');
  String get rptExportSelection => _p('تصدير المحدد', 'Export selection');
  String get rptExportCsv => _p('تصدير CSV (Excel)', 'Export CSV (Excel)');
  String get rptPrint => _p('معاينة وطباعة', 'Preview and print');
  String get rptExported => _p('تم حفظ الملف.', 'File saved.');
  String get rptEmpty =>
      _p('لا توجد بيانات في هذه الفترة', 'No data in this period');
  String get rptEmptyHint => _p(
    'جرّب فترة أطول أو غيّر عوامل التصفية.',
    'Try a longer period or change the filters.',
  );
  String get rptChangeDates => _p('تغيير التاريخ', 'Change dates');
  String get rptLoadFailed =>
      _p('تعذّر تحميل التقرير.', 'The report could not be loaded.');
  String get rptTruncated => _p(
    'النتيجة كبيرة جداً؛ يظهر جزء منها فقط. ضيّق الفترة أو التصفية.',
    'The result is very large; only part of it is shown. Narrow the period or filters.',
  );
  String get rptBalanced => _p('الميزان متوازن', 'Balanced');
  String get rptNotBalanced => _p('الميزان غير متوازن', 'Not balanced');
  String rptRowsCount(int n) => _p('$n صف', '$n rows');

  // Presets
  String get rptPresets => _p('الإعدادات المحفوظة', 'Saved settings');
  String get rptSavePreset =>
      _p('حفظ الإعدادات الحالية باسم…', 'Save current settings as…');
  String get rptPresetName => _p('اسم الإعدادات', 'Settings name');
  String get rptDeletePreset => _p('حذف', 'Delete');
  String get rptNoPresets => _p('لا توجد إعدادات محفوظة', 'No saved settings');

  // Print
  String get rptPrintedBy => _p('طُبع بواسطة', 'Printed by');
  String get rptFilters => _p('عوامل التصفية', 'Filters');
  String get rptSignPrepared => _p('أعدّه', 'Prepared by');
  String get rptSignReviewed => _p('راجعه', 'Reviewed by');
  String get rptSignApproved => _p('اعتمده', 'Approved by');
  String get rptLandscape => _p('أفقي', 'Landscape');
  String get rptPortrait => _p('عمودي', 'Portrait');

  // Converted reports
  String get rptAgingCustomers =>
      _p('أعمار الديون - العملاء', 'Receivables aging');
  String get rptAgingCustomersDesc => _p(
    'ما على كل عميل موزعاً حسب عمر الفاتورة',
    'What each customer owes, by invoice age',
  );
  String get rptAgingSuppliers =>
      _p('أعمار الديون - الموردون', 'Payables aging');
  String get rptAgingSuppliersDesc => _p(
    'ما عليك لكل مورد موزعاً حسب عمر الفاتورة',
    'What you owe each supplier, by invoice age',
  );
  String get rptTrialBalance => _p('ميزان المراجعة', 'Trial balance');
  String get rptTrialBalanceDesc => _p(
    'مجاميع المدين والدائن لكل حساب مجمّعة حسب النوع',
    'Debit and credit totals per account, grouped by type',
  );
  String get rptLedger =>
      _p('كشف حساب (دفتر الأستاذ)', 'Account statement (ledger)');
  String get rptLedgerDesc => _p(
    'حركة حساب واحد مع الرصيد الافتتاحي والختامي',
    'One account with opening and closing balances',
  );
  String get rptSalesByProduct => _p('المبيعات حسب الصنف', 'Sales by item');
  String get rptSalesByProductDesc => _p(
    'الكمية والإيراد والتكلفة والربح لكل صنف، مع التجميع حسب الفئة',
    'Quantity, revenue, cost and profit per item, grouped by category',
  );
  String get rptStockCard => _p('بطاقة صنف', 'Stock card');
  String get rptStockCardDesc => _p(
    'الرصيد الافتتاحي والوارد والمنصرف والرصيد لصنف واحد',
    'Opening, in, out and balance for one item',
  );
  String get rptAccount => _p('الحساب', 'Account');
  String get rptContact => _p('العميل أو المورد', 'Customer or supplier');
  String get rptProduct => _p('الصنف', 'Item');
  String get rptCategory => _p('الفئة', 'Category');
  String get rptCode => _p('الرمز', 'Code');
  String get rptType => _p('النوع', 'Type');
  String get rptStatement => _p('البيان', 'Description');
  String get rptDebit => _p('مدين', 'Debit');
  String get rptCredit => _p('دائن', 'Credit');
  String get rptBalance => _p('الرصيد', 'Balance');
  String get rptIn => _p('وارد', 'In');
  String get rptOut => _p('منصرف', 'Out');
  String get rptDocs => _p('عدد المستندات', 'Documents');
  String get rptBucketCurrent => _p('0 - 30 يوماً', '0-30 days');
  String get rptBucket31 => _p('31 - 60 يوماً', '31-60 days');
  String get rptBucket61 => _p('61 - 90 يوماً', '61-90 days');
  String get rptBucket90 => _p('أكثر من 90 يوماً', 'Over 90 days');
  String get rptQty => _p('الكمية', 'Quantity');
  String get rptRevenue => _p('الإيراد', 'Revenue');
  String get rptCost => _p('التكلفة', 'Cost');
  String get rptProfit => _p('الربح', 'Profit');
  String get rptMargin => _p('هامش الربح %', 'Margin %');
  String get rptStockNow => _p('المخزون الحالي', 'Stock now');
  String get rptAssets => _p('الأصول', 'Assets');
  String get rptLiabilities => _p('الالتزامات', 'Liabilities');
  String get rptEquity => _p('حقوق الملكية', 'Equity');
  String get rptIncome => _p('الإيرادات', 'Income');
  String get rptExpenses => _p('المصروفات', 'Expenses');
  String get rptDifference => _p('الفرق', 'Difference');
  String get rptUncategorized => _p('بدون فئة', 'No category');
}
