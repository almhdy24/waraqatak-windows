import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../localization/app_localizations.dart';
import '../localization/desktop_cloud_strings.dart';
import '../screens/access/pin_lock_screen.dart';
import '../screens/main_shell.dart';
import '../screens/about_screen.dart';
import '../services/cloud/cloud_clients.dart';
import '../services/access/access_guard.dart';
import '../services/access/permission_registry.dart';
import '../services/access/session_manager.dart';
import '../services/backup_service.dart';
import '../services/desktop_backup.dart';
import '../services/license_service.dart';
import 'access/sensitive_action_gate.dart';
import 'activation_key_input_widget.dart';
import 'app_snackbar.dart';
import 'connection_check.dart';
import 'device_fingerprint_tile.dart';
import '../screens/sync/join_group_screen.dart';
import '../localization/sync_strings.dart';

abstract interface class ImportSource {
  Future<bool> restore(BuildContext context, {String? path});
}

class LocalBackupSource implements ImportSource {
  const LocalBackupSource();

  @override
  Future<bool> restore(BuildContext context, {String? path}) async {
    if (!SessionManager.instance.isOwnerSession || !AccessGuard.can(PermissionRegistry.backupRestore)) return false;
    final selected = path ?? (await FilePicker.pickFile(type:FileType.custom,allowedExtensions:['waraq']))?.path;
    if (selected == null || !selected.toLowerCase().endsWith('.waraq') || !context.mounted) return false;
    final l = AppLocalizations.of(context);
    final confirmed = await SensitiveActionGate.confirmOrReauthenticate(context,
      title:l.confirmRestore,message:'${l.restoreWarning}\n$selected',
      confirmLabel:l.restore,cancelLabel:l.cancel,isDestructive:true,requireOwner:true);
    if (!confirmed) return false;
    DesktopBackup.restoring = true;
    try {
      await DesktopBackup.waitUntilIdle();
      if (!context.mounted) return false;
      final done = await BackupService.restoreBackup(context:context,droppedPath:selected);
      if (done) await SessionManager.instance.retryInit();
      return done;
    } finally {
      DesktopBackup.restoring = false;
    }
  }
}

class StartupGate extends StatefulWidget {
  const StartupGate({super.key,this.source=const LocalBackupSource(),this.phoneSource=const PhoneLinkSource()});
  final ImportSource source;

  /// A new PC can start by linking to the phone (device sync, contract 10).
  final ImportSource phoneSource;

  @override
  State<StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends State<StartupGate> {
  static const drops = MethodChannel('com.elmahdi.waraqatak/drop');
  final service = LicenseService.instance;
  bool busy=false, activating=false, leaving=false, restoring=false;

  @override
  void initState() {
    super.initState();
    drops.setMethodCallHandler((call) async {
      if (!mounted || ModalRoute.of(context)?.isCurrent != true || call.method != 'restore' || call.arguments is! String) return;
      await restore(call.arguments as String);
    });
    check();
  }

  @override
  void dispose() {
    if (!leaving) drops.setMethodCallHandler(null);
    super.dispose();
  }

  Future<void> enterIfVerified() async {
    final grant = await service.checkEntitlement(force:true);
    if (!mounted || leaving || restoring || (!grant.isSubscriptionActive && !service.previouslyConfirmed)) return;
    leaving=true;
    drops.setMethodCallHandler(null);
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder:(_) => const MainShell()));
  }

  Future<void> check({bool start=false}) async {
    if (busy || activating || restoring || leaving) return;
    setState(() => busy=true);
    try {
      if (start) {
        await service.syncTrialWithServer(start:true);
      } else {
        await service.refreshServer();
      }
      await enterIfVerified();
    } finally {
      if (mounted) setState(() => busy=false);
    }
  }

  Future<void> restore([String? path, ImportSource? from]) async {
    if (restoring || activating || leaving) return;
    final l=AppLocalizations.of(context);
    setState(() => restoring=true);
    try {
      if (await (from ?? widget.source).restore(context,path:path) && mounted) {
        AppSnackBar.show(context,l.operationSuccessful,severity:AppSnackBarSeverity.success);
      }
    } catch(e) {
      if (mounted) AppSnackBar.show(context,switch(e) {
        RestoreProtectionException error => error.localized(l),
        BackupDecryptionException() => l.backupIncorrectPassword,
        BackupUnsupportedVersionException() => l.backupUpdateRequired,
        _ => l.backupIntegrityFailed,
      },severity:AppSnackBarSeverity.error);
    } finally {
      if (mounted) setState(() => restoring=false);
    }
    if (mounted && !busy) await enterIfVerified();
  }

  Future<void> export() async {
    final l=AppLocalizations.of(context);
    setState(() => restoring=true);
    try {
      if (await BackupService.createBackupUserChosen(dialogTitle:l.saveBackupTo) && mounted) {
        AppSnackBar.show(context,l.backupSavedTo,severity:AppSnackBarSeverity.success);
      }
    } catch(_) {
      if (mounted) AppSnackBar.show(context,l.backupSaveFailed,severity:AppSnackBarSeverity.error);
    } finally {
      if (mounted) setState(() => restoring=false);
    }
    if (mounted && !busy) await enterIfVerified();
  }

  @override
  Widget build(BuildContext context) {
    final l=AppLocalizations.of(context);
    final disabled=busy || activating || restoring || leaving;
    return ListenableBuilder(listenable:SessionManager.instance,builder:(context,_) {
      if (SessionManager.instance.isLocked) return const PinLockScreen();
      final configured = CloudClients.isConfigured;
      final actions = Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        if (configured && (service.canStartTrial || service.lastOfferedTrial)) ...[
          FilledButton.icon(onPressed:disabled || !service.canStartTrial || service.connectionFailure != null ? null : () => check(start:true),
            icon:const Icon(Icons.timer_outlined),label:Text(l.startServerTrial)),
          const SizedBox(height:16),
        ],
        if (SessionManager.instance.isOwnerSession) ...[
          OutlinedButton.icon(onPressed:restoring || activating ? null : () => restore(),
            icon:const Icon(Icons.folder_open),label:Text(l.importData)),
          Text(l.desktopDrop,textAlign:TextAlign.center),
          OutlinedButton.icon(key:const ValueKey('import_from_phone'),onPressed:restoring || activating ? null : () => restore(null,widget.phoneSource),
            icon:const Icon(Icons.install_mobile),label:Text(l.importFromPhone)),
          TextButton(onPressed:disabled ? null : export,child:Text(l.backupBeforeActivation)),
        ],
        if (configured && service.connectionFailure != null) Text(l.cloudError(service.connectionFailure!),
            style:TextStyle(color:Theme.of(context).colorScheme.error)),
        Wrap(spacing:8,children:[
          if (configured) TextButton(onPressed:disabled ? null : () => check(),child:Text(l.retry)),
          TextButton(onPressed:disabled ? null : () => ConnectionCheckPage.open(context),child:Text(l.connectionCheck)),
        ]),
      ]);
      final keyInput = !configured
          ? Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text(l.incompleteInstall,style:TextStyle(color:Theme.of(context).colorScheme.error)),
              const SizedBox(height:12),
              OutlinedButton.icon(icon:const Icon(Icons.support_agent),
                onPressed:() => Navigator.push(context,MaterialPageRoute(builder:(_) => const AboutScreen())),
                label:Text(l.supportAndContact)),
            ])
          : AbsorbPointer(absorbing:restoring,child:ExcludeFocus(excluding:restoring,
        child:ActivationKeyInputWidget(autofocus:true,enabled:!busy && !restoring,onActivated:enterIfVerified,
          onLoadingChanged:(value) {if (mounted) setState(() => activating=value);})));
      return Scaffold(body:Center(child:SingleChildScrollView(padding:const EdgeInsets.all(20),
        child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:940),child:Column(
          crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(l.firstStart,style:Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height:8),
            if (configured) Text(l.firstInternet),
            if (busy || restoring) const LinearProgressIndicator(),
            const SizedBox(height:12),
            Card(child:Padding(padding:const EdgeInsets.all(20),child:LayoutBuilder(builder:(context,size) =>
              size.maxWidth >= 740 ? Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
                Expanded(flex:6,child:keyInput),const SizedBox(width:32),Expanded(flex:5,child:actions),
              ]) : Column(children:[keyInput,const Divider(height:32),actions])))),
            const SizedBox(height:8),
            const DeviceFingerprintTile(),
            Text(l.cloudPrivacy,style:Theme.of(context).textTheme.bodySmall),
          ])))));
    });
  }
}
