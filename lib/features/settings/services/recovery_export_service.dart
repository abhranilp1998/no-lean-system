import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/app_notice.dart';
import '../../recovery/application/recovery_controller.dart';
import '../../recovery/application/recovery_provider.dart';
import '../../recovery/presentation/backup_preview_sheet.dart';
import '../../recovery/presentation/relapse_auth_dialog.dart';
import '../../recovery/services/backup_service.dart';
import '../../recovery/services/android_document_export.dart';
import '../../recovery/services/feedback_notes_backup.dart';
import '../../withdrawal/data/symptom_checkin_store.dart';

/// Saves a JSON backup. Cancelling the Save screen shows nothing: no error
/// and no false "ready" notice.
Future<void> exportRecoveryData(
  BuildContext context,
  RecoveryController recovery, {
  BackupService? service,
}) async {
  try {
    await recovery.refreshReflectionSeal();
    final backup = service ?? BackupService();
    final plan = backup.planBackup(
      recovery.events,
      preferences: recovery.portablePreferences,
      zones: recovery.zones,
      letters: await recovery.lettersForBackup(),
      withdrawal: await _withdrawalSection(),
      companion: recovery.companion,
      taper: recovery.taper,
      realityCheck: recovery.realityCheck,
      hiddenDuplicates: recovery.hiddenDuplicates,
      feedbackNotes: await exportFeedbackNotes(),
      reflection: recovery.reflection.persisted,
    );
    final saved = await backup.exportJson(jsonEncode(plan.payload));
    if (saved && context.mounted) {
      final voice = plan.voiceNotice;
      AppNotice.show(
        context,
        'RECOVERY EXPORT READY // SECURE PIN EXCLUDED.'
        '${voice == null ? '' : ' ${voice[0].toUpperCase()}${voice.substring(1)}.'}',
        type: AppNoticeType.success,
      );
    }
  } catch (error) {
    if (context.mounted) {
      AppNotice.show(
        context,
        error is ExportSaveException
            ? 'EXPORT FAILED // ${error.message}'
            : error is FormatException
            ? 'EXPORT FAILED // ${error.message}'
            : 'EXPORT FAILED // YOUR LOCAL DATA IS STILL INTACT.',
        type: AppNoticeType.error,
      );
    }
  }
}

Future<Map<String, Object>?> _withdrawalSection() async {
  try {
    return await SymptomCheckInStore().exportSection();
  } catch (_) {
    return null;
  }
}

Future<void> exportRecoveryCsv(
  BuildContext context,
  RecoveryController recovery, {
  BackupService? service,
}) async {
  try {
    final saved = await (service ?? BackupService()).exportEventsCsv(
      recovery.events,
    );
    if (saved && context.mounted) {
      AppNotice.show(
        context,
        'CSV READY // ${recovery.events.length} EVENTS. NOTES ARE INCLUDED: SHARE WITH CARE.',
        type: AppNoticeType.success,
      );
    }
  } catch (error) {
    if (context.mounted) {
      AppNotice.show(
        context,
        error is ExportSaveException
            ? 'CSV EXPORT FAILED // ${error.message}'
            : 'CSV EXPORT FAILED // YOUR LOCAL DATA IS STILL INTACT.',
        type: AppNoticeType.error,
      );
    }
  }
}

Future<void> importRecoveryData(BuildContext context, WidgetRef ref) async {
  try {
    final service = BackupService();
    final preview = await service.pickAndValidateBackup();

    if (preview == null) return; // User canceled

    if (!context.mounted) return;

    final choice = await BackupPreviewSheet.show(context, preview);
    if (choice != null && context.mounted) {
      final recovery = ref.read(recoveryProvider);
      var result = await recovery.mergeImportedEvents(
        preview.events,
        importedZones: preview.zones,
        importedLetters: preview.letters,
        importedCompanion: preview.companion,
        importedTaper: preview.taper,
        importedRealityCheck: preview.realityCheck,
        importedReflection: preview.reflection,
        importedHidden: preview.hiddenDuplicates,
        preferences: preview.preferences,
        restorePreferences: choice.restorePreferences,
      );
      if (result == ProtectedActionResult.authenticationRequired &&
          context.mounted) {
        final pin = await showRelapsePinDialog(
          context,
          actionLabel: 'MERGE BACKUP',
        );
        if (pin == null) return;
        result = await recovery.mergeImportedEvents(
          preview.events,
          importedZones: preview.zones,
          importedLetters: preview.letters,
          importedCompanion: preview.companion,
          importedTaper: preview.taper,
          importedRealityCheck: preview.realityCheck,
          importedReflection: preview.reflection,
          importedHidden: preview.hiddenDuplicates,
          preferences: preview.preferences,
          restorePreferences: choice.restorePreferences,
          pin: pin,
          tryBiometrics: false,
        );
      }
      if (result != ProtectedActionResult.completed) {
        if (context.mounted) {
          AppNotice.show(
            context,
            result == ProtectedActionResult.lockedOut
                ? result.failureMessage
                : 'Authentication failed. History was not changed.',
            type: AppNoticeType.error,
          );
        }
        return;
      }
      try {
        await recovery.mergeImportedPlans(preview.preferences);
        await SymptomCheckInStore().importSection(preview.withdrawal);
        await importFeedbackNotes(preview.feedbackNotes);
      } catch (_) {
        // Check-ins are optional; events already merged.
      }
      try {
        // Write imported voice files that this phone does not already have.
        // Never overwrites a local recording.
        await recovery.importVoiceAudio(preview.letters);
        // Seal imported plain notes under this phone's key (PIN set), and
        // see which sealed ones need the PIN they were saved under.
        await recovery.secureFutureNotes();
      } catch (_) {
        // Notes keep their current state; nothing is lost.
      }
      if (context.mounted) {
        final keptWindow = recovery.lastImportKeptRiskWindow;
        final locked = recovery.lockedNoteIds.length;
        final merged = choice.restorePreferences
            ? keptWindow
                  ? 'BACKUP MERGED // CUSTOMIZATIONS RESTORED. RISK WINDOW KEPT — THE BACKUP WOULD HAVE SHORTENED LOCK HOURS. CHANGE IT IN SETTINGS WITH YOUR PIN IF YOU WANT.'
                  : 'BACKUP MERGED // EVENTS AND CUSTOMIZATIONS RESTORED.'
            : 'BACKUP MERGED // EVENTS UPDATED.';
        AppNotice.show(
          context,
          '$merged'
          '${locked > 0 ? ' $locked NOTE${locked == 1 ? '' : 'S'} NEED THE PIN YOU HAD WHEN YOU SAVED THEM: OPEN NOTES TO UNLOCK.' : ''}',
          type: AppNoticeType.success,
        );
      }
    }
  } catch (error) {
    if (context.mounted) {
      final detail = error is FormatException
          ? error.message.toString()
          : 'The selected file could not be imported.';
      AppNotice.show(
        context,
        'IMPORT FAILED // $detail',
        type: AppNoticeType.error,
      );
    }
  }
}
