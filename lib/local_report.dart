// =====================================================================
// LOCAL_REPORT.DART
// Replaces the old Telegram sender: writes screening results to a .txt
// file in the device's temporary cache directory, instead of pushing
// them to a developer-owned Telegram bot. The UI then shows this text
// in a popup with a "Copy to Clipboard" button (see report_dialog.dart).
// =====================================================================

import 'dart:io';
import 'package:path_provider/path_provider.dart';

class LocalReportWriter {
  /// Writes [content] to a timestamped .txt file inside the app's cache
  /// directory (getTemporaryDirectory()), and returns the resulting
  /// File. Old report files are not auto-deleted by us; Android may
  /// clear the cache directory on its own when space is needed, which
  /// is expected/fine since these are meant to be transient.
  Future<File> writeReport(String content, {String prefix = 'report'}) async {
    final dir = await getTemporaryDirectory();
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final file = File('${dir.path}/${prefix}_$timestamp.txt');
    await file.writeAsString(content);
    return file;
  }
}
