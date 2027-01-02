import '../core/constants/app_constants.dart';
import '../services/app_ops_service.dart';

/// Represents a subscription plan option in Waraqatak Pro.
class SubscriptionPlan {
  final String id;
  final int durationMonths;
  final int priceUsdCents;
  final bool isFeatured;

  const SubscriptionPlan({
    required this.id,
    required this.durationMonths,
    required this.priceUsdCents,
    this.isFeatured = false,
  });

  static const _monthlyCents = 399;
  static const List<SubscriptionPlan> allPlans = [
    SubscriptionPlan(
      id: '1_year',
      durationMonths: 12,
      priceUsdCents: 2999,
      isFeatured: true,
    ),
    SubscriptionPlan(id: '6_months', durationMonths: 6, priceUsdCents: 1799),
    SubscriptionPlan(id: '3_months', durationMonths: 3, priceUsdCents: 999),
    SubscriptionPlan(id: '1_month', durationMonths: 1, priceUsdCents: _monthlyCents),
  ];

  int get _monthlyTotal => durationMonths * _monthlyCents;
  int? get savingsUsdCents =>
      durationMonths > 1 ? _monthlyTotal - priceUsdCents : null;
  int? get originalPriceUsdCents => isFeatured ? _monthlyTotal : null;
  int? get discountPercent => isFeatured
      ? ((_monthlyTotal - priceUsdCents) * 100 / _monthlyTotal).floor()
      : null;
  int? get monthlyEquivalentUsdCents =>
      isFeatured ? (priceUsdCents / durationMonths).round() : null;

  static String formatUsd(int cents) => (cents / 100).toStringAsFixed(2);

  /// Retrieves the support WhatsApp number from remote config or default constants.
  static String getSupportWhatsAppNumber() {
    final remote = AppOpsService.instance.getString('support_whatsapp');
    if (remote != null && remote.trim().isNotEmpty) {
      final sanitized = remote.trim().replaceAll(RegExp(r'[^0-9]'), '');
      if (sanitized.isNotEmpty) return sanitized;
    }
    return AppConstants.whatsappNumber;
  }

  /// Constructs the prefilled message for WhatsApp subscription inquiries.
  static String generateWhatsAppMessage({
    required SubscriptionPlan plan,
    required String planTitle,
    required String durationText,
    String? deviceId,
    bool isArabic = true,
  }) {
    final priceStr = formatUsd(plan.priceUsdCents);
    final cleanDeviceId = (deviceId != null && deviceId.trim().isNotEmpty)
        ? deviceId.trim()
        : null;

    if (isArabic) {
      final buffer = StringBuffer();
      buffer.writeln('السلام عليكم،');
      buffer.writeln('أود الاشتراك في باقة ورقتك برو (Waraqatak Pro):');
      buffer.writeln('• الباقة: $planTitle ($durationText)');
      buffer.writeln('• السعر: $priceStr USD');
      if (plan.savingsUsdCents case final savings?) {
        buffer.writeln(
          '• التوفير: ${formatUsd(savings)} USD مقارنةً بالاشتراك الشهري.',
        );
      }
      if (cleanDeviceId != null) {
        buffer.writeln('• معرف جهازي: $cleanDeviceId');
      }
      buffer.writeln('');
      buffer.writeln('تطبيق: ورقتك | Waraqatak By Elmahdi Dev');
      buffer.writeln('يرجى تزويدي ببيانات الدفع ومفتاح التفعيل.');
      buffer.write('شكراً لكم!');
      return buffer.toString();
    } else {
      final buffer = StringBuffer();
      buffer.writeln('Hello,');
      buffer.writeln('I would like to subscribe to Waraqatak Pro:');
      buffer.writeln('• Plan: $planTitle ($durationText)');
      buffer.writeln('• Price: $priceStr USD');
      if (plan.savingsUsdCents case final savings?) {
        buffer.writeln(
          '• Savings: ${formatUsd(savings)} USD compared with the monthly plan.',
        );
      }
      if (cleanDeviceId != null) {
        buffer.writeln('• Device ID: $cleanDeviceId');
      }
      buffer.writeln('');
      buffer.writeln('App: ورقتك | Waraqatak By Elmahdi Dev');
      buffer.writeln('Please provide payment details and the activation key.');
      buffer.write('Thank you!');
      return buffer.toString();
    }
  }

  /// Generates the full WhatsApp HTTPS Uri to open in an external application.
  static Uri generateWhatsAppUri({
    required SubscriptionPlan plan,
    required String planTitle,
    required String durationText,
    String? deviceId,
    bool isArabic = true,
    String? customPhoneNumber,
  }) {
    final phone = customPhoneNumber ?? getSupportWhatsAppNumber();
    final message = generateWhatsAppMessage(
      plan: plan,
      planTitle: planTitle,
      durationText: durationText,
      deviceId: deviceId,
      isArabic: isArabic,
    );
    return Uri.https('wa.me', '/$phone', {'text': message});
  }
}
