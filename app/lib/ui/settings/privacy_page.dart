import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../desktop/platform.dart';
import '../../l10n/l10n.dart';
import '../../state/credential_recovery.dart';
import '../../state/engine_settings_state.dart';
import '../../state/recents_preview.dart';
import '../engine_settings/namespace_copy.dart';
import '../phone/phone_control_screen.dart';
import '../share_code/profile_share_sheet.dart';
import '../share_code/share_code_host.dart';
import '../shell/page_frame.dart';
import 'app_settings_backup_dialog.dart';
import 'credential_recovery_dialog.dart';
import 'settings_widgets.dart';

class PrivacyPage extends ConsumerWidget {
  const PrivacyPage({super.key});


  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return AppPage.list(
      title: l10n.hubPrivacy,
      children: [
        SettingsSection(
          title: l10n.hubPrivacySharing,
          children: [
            SettingsTile(spot: Spots.shareConfig, onTap: () => unawaited(showShareProfileSheet(context))),
            SettingsTile(
              spot: Spots.importConfig,
              subtitle: '.dshgo',
              onTap: () => unawaited(pickProfileShare(context)),
            ),
            SettingsTile(spot: Spots.appSettingsBackup, onTap: () => unawaited(showAppSettingsBackup(context, ref))),
          ],
        ),
        if (ref.watch(recentsPreviewHiddenProvider).value case final hidden?)
          SettingsSection(
            title: l10n.commonThisPhone,
            children: [
              SettingsSwitchTile(
                spot: Spots.recentsPreview,
                subtitle: l10n.hubRecentsPreviewHint,
                value: hidden,
                onChanged: (next) async {
                  final saved = await ref.read(recentsPreviewHiddenProvider.notifier).setHidden(next);
                  if (!saved && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.commonSaveFailedRetry)));
                  }
                },
              ),
            ],
          ),
        if (ref.watch(credentialsUnreadableProvider).value ?? false)
          SettingsSection(
            title: l10n.harmonyCredentialsSection,
            children: [
              SettingsTile(
                title: l10n.harmonyCredentialsClear,
                subtitle: l10n.harmonyCredentialsUnreadable,
                danger: true,
                onTap: () => unawaited(confirmCredentialRecovery(context, ref)),
              ),
            ],
          ),
        if (!isDesktop)
          SettingsSection(
            title: l10n.phoneLocalOcrTitle,
            footer: Text('${l10n.phoneLocalOcrDisclosure}\n\n${l10n.phoneLocalOcrDetails}'),
            children: [
              ListTile(
                title: Text(l10n.phoneLocalOcrTitle),
                onTap: () => unawaited(
                  Navigator.of(context).push<void>(MaterialPageRoute<void>(builder: (_) => const PhoneControlScreen())),
                ),
              ),
            ],
          ),
      ],
    );
  }
}
