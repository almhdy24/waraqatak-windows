import '../desktop/shell/editor_pop_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../localization/app_localizations.dart';

import '../services/license_service.dart';
import '../widgets/access/screen_access_gate.dart';
import '../widgets/activation_key_input_widget.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/responsive.dart';

/// Desktop key entry and activation result.
class ActivationScreen extends StatefulWidget {
  const ActivationScreen({super.key, this.initialFocusKeyInput = false});

  final bool initialFocusKeyInput;

  @override
  State<ActivationScreen> createState() => _ActivationScreenState();
}

class _ActivationScreenState extends State<ActivationScreen> {
  bool _success = false;
  bool _loading = false;
  bool _animateCheck = false;
  String? _deviceId;

  @override
  void initState() {
    super.initState();
    _loadDeviceId();
  }

  Future<void> _loadDeviceId() async {
    try {
      final id = await LicenseService.instance.getOrCreateDeviceId();
      if (mounted) setState(() => _deviceId = id);
    } catch (_) {}
  }

  void _onSuccess() {
    HapticFeedback.mediumImpact();
    setState(() {
      _success = true;
      _loading = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        setState(() => _animateCheck = true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return EditorPopScope(
      title: l10n.proSubscriptionTitle,
      saving: () => _loading,
      dirty: () => false,
      child: _buildScreen(context, l10n),
    );
  }

  Widget _buildScreen(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final textTheme = theme.textTheme;

    return ScreenAccessGate(
      screenType: ActivationScreen,
      child: PopScope(
        canPop: !_loading,
        onPopInvokedWithResult: (didPop, result) {
          if (didPop) return;
          if (_success) {
            Navigator.pop(context, true);
          } else if (!_loading) {
            Navigator.pop(context, false);
          }
        },
        child: Scaffold(
          appBar: AppBar(
            title: Text(l10n.proSubscriptionTitle),
            centerTitle: true,
            leading: BackButton(
              onPressed: _loading
                  ? null
                  : () => Navigator.pop(context, _success ? true : false),
            ),
          ),
          body: ResponsiveCenter(
            maxWidth: 680,
            child: SafeArea(
              child: _success
                  ? _buildSuccess(l10n, cs, textTheme)
                  : _buildSubscriptionLanding(l10n, cs, textTheme),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSubscriptionLanding(
    AppLocalizations l10n,
    ColorScheme cs,
    TextTheme textTheme,
  ) {
    final showKeyFirst = widget.initialFocusKeyInput;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showKeyFirst) ...[
            _buildAlreadyHaveKeySection(l10n, cs, textTheme),
            const SizedBox(height: 24),
          ],

          // ── Hero & Value Proposition ─────────────────────────────────────
          _buildHeroHeader(l10n, cs, textTheme),
          const SizedBox(height: 24),

          // ── "Already Have Key?" Section ─────────────────────────────────
          if (!showKeyFirst) ...[
            _buildAlreadyHaveKeySection(l10n, cs, textTheme),
            const SizedBox(height: 32),
          ],
        ],
      ),
    );
  }

  Widget _buildHeroHeader(
    AppLocalizations l10n,
    ColorScheme cs,
    TextTheme textTheme,
  ) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cs.primaryContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cs.primary.withValues(alpha: 0.2)),
      ),
      child: Column(
        children: [
          // Brand badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: cs.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(30),
            ),
            child: Text(
              l10n.proSubscriptionBrand,
              style: textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: cs.primary,
                letterSpacing: 0.3,
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Center Icon
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: cs.primary,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: cs.primary.withValues(alpha: 0.35),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: const Icon(
              Icons.stars_rounded,
              size: 36,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 14),

          // Subtitle / value proposition pitch
          Text(
            l10n.proSubscriptionSubtitle,
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium?.copyWith(
              color: cs.onSurfaceVariant,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 16),

          // 4 Pro Feature Highlights
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              _buildFeatureChip(
                Icons.receipt_long_rounded,
                l10n.proValuePointInvoices,
                cs,
                textTheme,
              ),
              _buildFeatureChip(
                Icons.inventory_2_rounded,
                l10n.proValuePointInventory,
                cs,
                textTheme,
              ),
              _buildFeatureChip(
                Icons.analytics_rounded,
                l10n.proValuePointReports,
                cs,
                textTheme,
              ),
              _buildFeatureChip(
                Icons.draw_rounded,
                l10n.proValuePointBranding,
                cs,
                textTheme,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFeatureChip(
    IconData icon,
    String label,
    ColorScheme cs,
    TextTheme textTheme,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: cs.surface.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: cs.primary),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: cs.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAlreadyHaveKeySection(
    AppLocalizations l10n,
    ColorScheme cs,
    TextTheme textTheme,
  ) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: cs.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.vpn_key_rounded, size: 20, color: cs.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.alreadyHaveKeyHeader,
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: cs.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.alreadyHaveKeyDesc,
                      style: textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Device ID row with quick copy action
          if (_deviceId != null && _deviceId!.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: cs.outlineVariant.withValues(alpha: 0.6),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.perm_device_information_rounded,
                    size: 16,
                    color: cs.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    l10n.myDeviceIdLabel,
                    style: textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _deviceId!,
                      style: textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        fontFamily: 'monospace',
                        color: cs.onSurface,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    tooltip: l10n.copyDeviceIdAction,
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: _deviceId!));
                      AppSnackBar.show(
                        context,
                        l10n.deviceIdCopiedSnack,
                        severity: AppSnackBarSeverity.success,
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],

          // Embedded key input widget
          ActivationKeyInputWidget(
            showHeader: false,
            autofocus: widget.initialFocusKeyInput,
            onLoadingChanged: (loading) {
              if (mounted) setState(() => _loading = loading);
            },
            onActivated: _onSuccess,
            onOutcome: (_) {
              if (mounted) setState(() => _loading = false);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSuccess(
    AppLocalizations l10n,
    ColorScheme cs,
    TextTheme textTheme,
  ) {
    final proFeatures = [
      l10n.proUnlockedPurchases,
      l10n.proUnlockedInventory,
      l10n.proUnlockedReports,
      l10n.proUnlockedWholesale,
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 16),
          Center(
            child: AnimatedScale(
              scale: _animateCheck ? 1.0 : 0.2,
              duration: const Duration(milliseconds: 600),
              curve: Curves.elasticOut,
              child: AnimatedOpacity(
                opacity: _animateCheck ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 300),
                child: Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    color: cs.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.check_circle_rounded,
                    size: 56,
                    color: cs.primary,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            l10n.activationSuccessTitle,
            textAlign: TextAlign.center,
            style: textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: cs.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.activationSuccessBody,
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium?.copyWith(
              color: cs.onSurfaceVariant,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 28),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cs.surfaceContainerLow,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: cs.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.whatProUnlockedTitle,
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: cs.primary,
                  ),
                ),
                const SizedBox(height: 12),
                for (final item in proFeatures) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Icon(
                          Icons.check_circle_outline_rounded,
                          size: 18,
                          color: cs.primary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            item,
                            style: textTheme.bodyMedium?.copyWith(height: 1.35),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 36),
          SizedBox(
            height: 52,
            child: FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: FilledButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                l10n.continueUsingApp,
                style: textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: cs.onPrimary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
