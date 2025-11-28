import 'dart:io';
import 'package:path_provider/path_provider.dart';

class DocumentStorage {
  static Future<String> saveImageToApp(File file) async {
    final dir = await getApplicationDocumentsDirectory();
    final newPath = "${dir.path}/scan_${DateTime.now().millisecondsSinceEpoch}.jpg";
    final newFile = await file.copy(newPath);
    return newFile.path;
  }
}
