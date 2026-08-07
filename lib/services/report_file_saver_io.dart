import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

Future<String?> savePdfFile(Uint8List bytes, String fileName) async {
  Directory? baseDirectory;

  if (Platform.isAndroid || Platform.isIOS) {
    final externalDownloads = await getExternalStorageDirectories(
      type: StorageDirectory.downloads,
    );
    baseDirectory = (externalDownloads != null && externalDownloads.isNotEmpty)
        ? externalDownloads.first
        : await getExternalStorageDirectory();
  }

  baseDirectory ??=
      await getDownloadsDirectory() ?? await getApplicationDocumentsDirectory();

  final reportsDirectory = Directory(
    '${baseDirectory.path}${Platform.pathSeparator}reports',
  );
  if (!reportsDirectory.existsSync()) {
    await reportsDirectory.create(recursive: true);
  }

  final file = File(
    '${reportsDirectory.path}${Platform.pathSeparator}$fileName',
  );
  await file.writeAsBytes(bytes, flush: true);
  return file.path;
}
