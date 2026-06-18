import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/export_settings.dart';

/// Remembers the user's last-used export settings across saves.
class ExportSettingsController extends Notifier<ExportSettings> {
  @override
  ExportSettings build() => const ExportSettings();

  void set(ExportSettings settings) => state = settings;
}

final exportSettingsProvider =
    NotifierProvider<ExportSettingsController, ExportSettings>(
  ExportSettingsController.new,
);
