import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'document_storage.dart';
import 'package:image_gallery_saver_plus/image_gallery_saver_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'dart:typed_data';


class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  File? scannedImage;

  Future<void> scanDocument() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.camera);

    if (picked != null) {
      setState(() => scannedImage = File(picked.path));
    }
  }

  Future<void> saveToApp() async {
    if (scannedImage == null) return;
    final path = await DocumentStorage.saveImageToApp(scannedImage!);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text("Saved inside app: $path")),
    );
  }


  Future<void> saveToGallery() async {
    if (scannedImage == null) return;

    // Ask permission
    var status = await Permission.storage.request();
    if (!status.isGranted) {
      return;
    }

    final bytes = await scannedImage!.readAsBytes();
    final result = await ImageGallerySaverPlus.saveImage(
      Uint8List.fromList(bytes),
      quality: 100,
      name: "scan_${DateTime.now().millisecondsSinceEpoch}",
    );

    if (result['isSuccess']) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Saved to gallery")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Document Scanner"),
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            scannedImage != null
                ? Image.file(scannedImage!, height: 250)
                : const Text("No document scanned"),

            const SizedBox(height: 20),

            ElevatedButton(
              onPressed: scanDocument,
              child: const Text("Scan Document"),
            ),

            const SizedBox(height: 10),

            ElevatedButton(
              onPressed: saveToApp,
              child: const Text("Save in App"),
            ),

            const SizedBox(height: 10),

            ElevatedButton(
              onPressed: saveToGallery,
              child: const Text("Save to Gallery"),
            ),
          ],
        ),
      ),
    );
  }
}
