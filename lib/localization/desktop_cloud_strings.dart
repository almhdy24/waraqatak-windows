import '../services/cloud/transport.dart';
import 'app_localizations.dart';

extension DesktopCloudStrings on AppLocalizations {
  String _pair(String ar,String en) => isArabic ? ar : en;
  String get connectionCheck => _pair('فحص الاتصال','Connection check');
  String get copyReport => _pair('نسخ التقرير','Copy report');
  String get clockTitle => _pair('فرق توقيت الكمبيوتر عن الخادم بالثواني','Clock difference in seconds');
  String get proxyTitle => _pair('وسيط الاتصال','System proxy');
  String get directConnection => _pair('اتصال مباشر','Direct');
  String get viaProxy => _pair('عبر وسيط','Proxy configured');
  String get dnsTitle => _pair('العثور على عنوان الخادم','Resolve server address');
  String get tcpTitle => _pair('الاتصال بالمنفذ 443','Connect to port 443');
  String get tlsTitle => _pair('التحقق من سلسلة شهادات الأمان','Validate certificate chain');
  String get certOwner => _pair('صاحب الشهادة','Subject');
  String get certIssuer => _pair('جهة الإصدار','Issuer');
  String get certDates => _pair('مدة الصلاحية','Validity');
  String get apiTitle => _pair('قراءة إعدادات ورقتك','Read app configuration');
  String get latencyTitle => _pair('زمن الطلب بالمللي ثانية','Request time in milliseconds');
  String get versionTitle => _pair('إصدار ورقتك ومكتبة الاتصال','App and SDK versions');
  String get prefixTitle => _pair('بداية بصمة الكمبيوتر','Fingerprint prefix');
  String get firstStart => _pair('مرحباً بك في ورقتك','Welcome to Waraqatak');
  String get firstInternet => _pair('تحتاج إلى الإنترنت في أول تشغيل لتأكيد التفعيل أو بدء التجربة. يمكنك استعادة بياناتك الآن حتى بدون اتصال.', 'Connect to the internet for first activation or trial. You can restore your backup offline.');
  String get startServerTrial => _pair('بدء التجربة المجانية','Start free trial');
  String get importData => _pair('استعادة بياناتي من ملف','Restore my backup');
  String get cloudPrivacy => _pair('للتحقق من التفعيل والتجربة نرسل معرّف التثبيت وبصمة مشفّرة لهذا الكمبيوتر، ولا نرسل رقم الجهاز الأصلي.', 'Verification sends an installation identifier and a hashed computer fingerprint, never the original machine identifier.');
  String get lastVerified => _pair('آخر تحقق من الخادم','Last server check');
  String get checkNow => _pair('تحقق مرة أخرى الآن','Check again now');
  String get cachedAccess => _pair('تعمل حالياً بآخر تفعيل مؤكّد.', 'Using the last verified grant.');
  String get cachedExpired => _pair('انتهت صلاحية آخر تحقق. اتصل بالإنترنت للتحقق من جديد.', 'Cached access has expired. Reconnect to verify.');
  String cloudError(CloudFailure error) => switch (error.issue) {
    CloudIssue.dns => _pair('تعذّر العثور على الخادم. تأكد من اتصال الشبكة ثم أعد المحاولة.', 'Check your network and retry the address lookup.'),
    CloudIssue.offline => _pair('لا يوجد اتصال. تأكد من الإنترنت ثم أعد المحاولة.', 'Reconnect to the internet and retry.'),
    CloudIssue.tls => _pair('تعذّر التحقق من شهادة الأمان. اضبط الساعة وحدّث ويندوز ثم اطلب من مسؤول الشبكة فحص الشهادات وبرنامج الحماية.', 'Check the clock, update Windows and ask your administrator to check trusted certificates and antivirus inspection.'),
    CloudIssue.clock => _pair('صحّح تاريخ الكمبيوتر والوقت والمنطقة الزمنية ثم أعد المحاولة.', 'Correct the computer date, time and time zone and retry.'),
    CloudIssue.proxy => _pair('راجع إعدادات وسيط الاتصال في ويندوز مع مسؤول الشبكة.', 'Check Windows proxy settings with your administrator.'),
    CloudIssue.timeout => _pair('تأخّر الرد. تحقق من الشبكة ثم أعد المحاولة.', 'Check your connection and retry the timed out request.'),
    CloudIssue.blocked || CloudIssue.redirect => _pair('الشبكة تمنع الاتصال أو تغيّر وجهته. جرّب شبكة موثوقة أخرى ثم تواصل مع الدعم.', 'Connection blocked or redirected. Try a trusted network or contact support.'),
    CloudIssue.throttled => error.retrySeconds == null
      ? _pair('طلبات كثيرة. انتظر قليلاً ثم أعد المحاولة.', 'Too many requests. Wait before retrying.')
      : _pair('أعد المحاولة بعد ${error.retrySeconds} ثانية.', 'Retry after ${error.retrySeconds} seconds.'),
    CloudIssue.oversized || CloudIssue.malformed => _pair('وصل رد غير صالح. أعد المحاولة ثم أرسل تقرير الاتصال للدعم.', 'Unexpected response. Retry or send the connection report to support.'),
    CloudIssue.configuration => _pair('إعدادات الاتصال غير مكتملة. اطلب من الدعم نسخة مهيّأة لهذا الكمبيوتر.', 'Contact support for a configured Windows build.'),
    CloudIssue.cancelled => _pair('توقف الفحص. أعد المحاولة.', 'Check cancelled. Retry.'),
    CloudIssue.unavailable => _pair('الخدمة غير متاحة الآن. حاول لاحقاً، وإذا استمرت المشكلة أرسل ملاحظة للدعم.', 'Try again later. If the issue persists, send feedback to support.'),
  };
}
