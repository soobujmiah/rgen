import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:share_plus/share_plus.dart';
import 'package:open_filex/open_filex.dart';

class StorageService {
  static Future<bool> requestStoragePermission() async {
    if (Platform.isAndroid) {
      if (await Permission.manageExternalStorage.isGranted) return true;
      final status = await Permission.storage.request();
      if (status.isGranted) return true;
      final manageStatus = await Permission.manageExternalStorage.request();
      return manageStatus.isGranted;
    }
    return true;
  }

  /// Save any byte payload (PDF, PNG, JPG) into the shared rgen folder.
  ///
  /// This is the single write path used for every artefact the app
  /// produces, so images land right beside the PDF they came from.
  static Future<String?> saveBytes({
    required Uint8List bytes,
    required String filename,
    required String subfolder,
  }) =>
      savePdf(bytes: bytes, filename: filename, subfolder: subfolder);

  static Future<String?> savePdf({
    required Uint8List bytes,
    required String filename,
    required String subfolder,
  }) async {
    await requestStoragePermission();

    final candidateDirs = [
      '/sdcard/Documents/rgen/$subfolder',
      '/storage/emulated/0/Documents/rgen/$subfolder',
      '/sdcard/Download/rgen/$subfolder',
    ];

    for (final dirPath in candidateDirs) {
      try {
        final dir = Directory(dirPath);
        if (!await dir.exists()) {
          await dir.create(recursive: true);
        }
        final file = File('$dirPath/$filename');
        await file.writeAsBytes(bytes);
        return file.path;
      } catch (_) {
        continue;
      }
    }

    // Fallback to app documents
    try {
      final appDocDir = await getApplicationDocumentsDirectory();
      final targetDir = Directory('${appDocDir.path}/rgen/$subfolder');
      if (!await targetDir.exists()) {
        await targetDir.create(recursive: true);
      }
      final file = File('${targetDir.path}/$filename');
      await file.writeAsBytes(bytes);
      return file.path;
    } catch (_) {
      return null;
    }
  }

  static Future<void> shareFile(String filePath, String title) async {
    final xfile = XFile(filePath);
    await Share.shareXFiles([xfile], text: title);
  }

  static Future<void> openFile(String filePath) async {
    await OpenFilex.open(filePath);
  }
}
