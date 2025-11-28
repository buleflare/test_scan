import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_gallery_saver_plus/image_gallery_saver_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:share_plus/share_plus.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:path/path.dart' as path;
import 'package:printing/printing.dart';

class ScannerPage extends StatefulWidget {
  @override
  State<ScannerPage> createState() => _ScannerPageState();
}

class _ScannerPageState extends State<ScannerPage> {
  List<Uint8List> scannedImages = [];
  bool _isSaving = false;
  bool _isGeneratingPDF = false;
  final ImagePicker _picker = ImagePicker();

  int _currentIndex = 0; // For bottom navigation

  // Enhanced document scanning with camera
  Future<void> _scanDocument() async {
    try {
      // Request camera permission
      var cameraStatus = await Permission.camera.status;
      if (!cameraStatus.isGranted) {
        cameraStatus = await Permission.camera.request();
        if (!cameraStatus.isGranted) {
          _showErrorSnackBar("Camera permission is required to scan documents");
          return;
        }
      }

      final XFile? pickedFile = await _picker.pickImage(
        source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.rear,
        maxWidth: 1920,
        maxHeight: 1080,
        imageQuality: 90,
      );

      if (pickedFile != null) {
        final bytes = await pickedFile.readAsBytes();
        setState(() {
          scannedImages.add(bytes);
        });
        _showSuccessSnackBar("Document scanned successfully!");
      }
    } catch (e) {
      _showErrorSnackBar("Scanning failed: $e");
    }
  }

  // Pick image from gallery
  Future<void> _pickFromGallery() async {
    try {
      final XFile? pickedFile = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1920,
        maxHeight: 1080,
        imageQuality: 90,
      );

      if (pickedFile != null) {
        final bytes = await pickedFile.readAsBytes();
        setState(() {
          scannedImages.add(bytes);
        });
        _showSuccessSnackBar("Image added from gallery!");
      }
    } catch (e) {
      _showErrorSnackBar("Failed to pick image: $e");
    }
  }

  // Save all images as PDF
  Future<void> exportPDFToStorage() async {
    if (scannedImages.isEmpty) return;
    if (_isGeneratingPDF) return;

    setState(() => _isGeneratingPDF = true);

    try {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          backgroundColor: Colors.white,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(Colors.blue),
              ),
              SizedBox(height: 16),
              Text(
                "Generating PDF...\nPlease wait",
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16),
              ),
            ],
          ),
        ),
      );

      // Request storage permission
      final status = await Permission.storage.status;
      if (!status.isGranted) {
        final requested = await Permission.storage.request();
        if (!requested.isGranted) {
          Navigator.pop(context);
          _showErrorSnackBar("Storage permission is required to save PDF");
          return;
        }
      }

      // Create PDF document
      final pdf = pw.Document();

      // Add cover page
      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          build: (pw.Context context) {
            return pw.Center(
              child: pw.Column(
                mainAxisAlignment: pw.MainAxisAlignment.center,
                children: [
                  pw.Text(
                    "Scanned Documents",
                    style: pw.TextStyle(
                      fontSize: 24,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 20),
                  pw.Text(
                    "Total Pages: ${scannedImages.length}",
                    style: pw.TextStyle(fontSize: 16),
                  ),
                  pw.SizedBox(height: 10),
                  pw.Text(
                    "Generated on: ${DateTime.now().toString().split(' ')[0]}",
                    style: pw.TextStyle(fontSize: 14),
                  ),
                ],
              ),
            );
          },
        ),
      );

      // Add scanned images
      for (int i = 0; i < scannedImages.length; i++) {
        try {
          final image = pw.MemoryImage(scannedImages[i]);
          pdf.addPage(
            pw.Page(
              pageFormat: PdfPageFormat.a4,
              build: (pw.Context context) {
                return pw.Padding(
                  padding: const pw.EdgeInsets.all(20),
                  child: pw.Center(
                    child: pw.Image(image, fit: pw.BoxFit.contain),
                  ),
                );
              },
            ),
          );
        } catch (e) {
          print("Error adding page ${i + 1}: $e");
        }
      }

      // Get directory
      Directory directory;
      try {
        if (Platform.isAndroid) {
          directory = Directory("/storage/emulated/0/Download");
          if (!await directory.exists()) {
            directory = await getExternalStorageDirectory() ?? await getApplicationDocumentsDirectory();
          }
        } else {
          directory = await getApplicationDocumentsDirectory();
        }
      } catch (e) {
        directory = await getApplicationDocumentsDirectory();
      }

      // Save PDF
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final fileName = "scanned_documents_$timestamp.pdf";
      final filePath = path.join(directory.path, fileName);
      final file = File(filePath);

      final pdfBytes = await pdf.save();
      await file.writeAsBytes(pdfBytes);

      if (Navigator.canPop(context)) {
        Navigator.pop(context);
      }

      _showSuccessSnackBar("✅ PDF saved to Downloads!");

    } catch (e) {
      if (Navigator.canPop(context)) {
        Navigator.pop(context);
      }
      _showErrorSnackBar("PDF generation failed: ${e.toString()}");
    } finally {
      setState(() => _isGeneratingPDF = false);
    }
  }

  // Save single image to gallery
  Future<void> saveToGallery(Uint8List image) async {
    if (_isSaving) return;
    setState(() => _isSaving = true);

    try {
      // Request storage permission
      if (Platform.isAndroid) {
        final status = await Permission.storage.status;
        if (!status.isGranted) {
          final requested = await Permission.storage.request();
          if (!requested.isGranted) {
            _showErrorSnackBar("Storage permission is required to save images");
            return;
          }
        }
      }

      if (Platform.isIOS) {
        final status = await Permission.photos.status;
        if (!status.isGranted) {
          final requested = await Permission.photos.request();
          if (!requested.isGranted) {
            _showErrorSnackBar("Photos permission is required to save images");
            return;
          }
        }
      }

      final result = await ImageGallerySaverPlus.saveImage(
        image,
        quality: 100,
        name: "scan_${DateTime.now().millisecondsSinceEpoch}",
      );

      bool isSuccess = Platform.isAndroid ? result['isSuccess'] == true : result != null;

      if (isSuccess) {
        _showSuccessSnackBar("✅ Image saved to gallery!");
      } else {
        _showErrorSnackBar("❌ Failed to save image to gallery");
      }
    } catch (e) {
      _showErrorSnackBar("Save error: $e");
    } finally {
      setState(() => _isSaving = false);
    }
  }

  // Share single image
  Future<void> shareImage(Uint8List image, int index) async {
    try {
      final tempDir = await getTemporaryDirectory();
      final file = File(path.join(tempDir.path, "scan_${DateTime.now().millisecondsSinceEpoch}_$index.png"));
      await file.writeAsBytes(image);

      await Share.shareXFiles(
        [XFile(file.path)],
        text: "Scanned Document",
      );
    } catch (e) {
      _showErrorSnackBar("Share failed: $e");
    }
  }

  // Delete image
  void deleteImage(int index) {
    setState(() {
      scannedImages.removeAt(index);
    });
    _showSuccessSnackBar("Image deleted");
  }

  // Clear all images
  void _clearAllImages() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text("Clear All Documents?"),
        content: Text("This will remove all ${scannedImages.length} scanned documents."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text("Cancel"),
          ),
          TextButton(
            onPressed: () {
              setState(() {
                scannedImages.clear();
              });
              Navigator.pop(context);
              _showSuccessSnackBar("All images cleared");
            },
            child: Text("Clear All", style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  // View image in full screen
  void viewImage(Uint8List image, int index) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ImageViewerPage(
          image: image,
          index: index,
          totalImages: scannedImages.length,
          onSave: () => saveToGallery(image),
        ),
      ),
    );
  }

  // Navigate to File Browser
  void _openFileBrowser() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => FileBrowserPage(),
      ),
    );
  }

  // Helper methods for snackbars
  void _showSuccessSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(Icons.check_circle, color: Colors.white),
            SizedBox(width: 8),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: Colors.green,
        duration: Duration(seconds: 3),
      ),
    );
  }

  void _showErrorSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(Icons.error, color: Colors.white),
            SizedBox(width: 8),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: Colors.red,
        duration: Duration(seconds: 4),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text("Document Scanner ${scannedImages.isNotEmpty ? '(${scannedImages.length})' : ''}"),
        backgroundColor: Colors.blue[700],
        actions: [
          if (scannedImages.isNotEmpty) ...[
            // PDF Export Button
            PopupMenuButton<String>(
              icon: _isGeneratingPDF
                  ? SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
                  : Icon(Icons.picture_as_pdf),
              onSelected: (value) async {
                switch (value) {
                  case 'save_pdf':
                    await exportPDFToStorage();
                    break;
                }
              },
              itemBuilder: (BuildContext context) => [
                PopupMenuItem(
                  value: 'save_pdf',
                  child: Row(
                    children: [
                      Icon(Icons.save_alt, color: Colors.blue),
                      SizedBox(width: 8),
                      Text("Save as PDF"),
                    ],
                  ),
                ),
              ],
            ),

            // File Browser Button
            IconButton(
              icon: Icon(Icons.folder_open),
              onPressed: _openFileBrowser,
              tooltip: "Browse Files",
            ),

            // More options
            PopupMenuButton<String>(
              icon: Icon(Icons.more_vert),
              onSelected: (value) {
                if (value == 'clear_all') {
                  _clearAllImages();
                } else if (value == 'add_gallery') {
                  _pickFromGallery();
                }
              },
              itemBuilder: (BuildContext context) => [
                PopupMenuItem(
                  value: 'add_gallery',
                  child: Row(
                    children: [
                      Icon(Icons.photo_library, color: Colors.blue),
                      SizedBox(width: 8),
                      Text("Add from Gallery"),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'clear_all',
                  child: Row(
                    children: [
                      Icon(Icons.delete_forever, color: Colors.red),
                      SizedBox(width: 8),
                      Text("Clear All"),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),

      // Bottom Navigation Bar
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: (index) {
          setState(() {
            _currentIndex = index;
          });
          if (index == 1) {
            _openFileBrowser();
          }
        },
        items: [
          BottomNavigationBarItem(
            icon: Icon(Icons.scanner),
            label: 'Scanner',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.folder),
            label: 'Files',
          ),
        ],
      ),

      // Floating Action Buttons
      floatingActionButton: scannedImages.isEmpty ? null : Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          FloatingActionButton.small(
            onPressed: _isGeneratingPDF ? null : exportPDFToStorage,
            child: _isGeneratingPDF
                ? SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
                : Icon(Icons.picture_as_pdf),
            backgroundColor: _isGeneratingPDF ? Colors.grey : Colors.purple,
            heroTag: "pdf_fab",
          ),
          SizedBox(height: 16),
          FloatingActionButton.small(
            onPressed: _isGeneratingPDF ? null : _pickFromGallery,
            child: Icon(Icons.photo_library),
            backgroundColor: _isGeneratingPDF ? Colors.grey : Colors.green,
            heroTag: "gallery_fab",
          ),
          SizedBox(height: 16),
        ],
      ),

      body: _currentIndex == 0 ? _buildScannerTab() : Container(),
    );
  }

  Widget _buildScannerTab() {
    return scannedImages.isEmpty
        ? Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.document_scanner, size: 80, color: Colors.grey[400]),
          SizedBox(height: 20),
          Text(
            "No Scanned Documents",
            style: TextStyle(fontSize: 18, color: Colors.grey[600], fontWeight: FontWeight.bold),
          ),
          SizedBox(height: 10),
          Text(
            "Scan documents and export as PDF",
            style: TextStyle(color: Colors.grey[500]),
          ),
          SizedBox(height: 30),
          ElevatedButton.icon(
            onPressed: _scanDocument,
            icon: Icon(Icons.camera_alt),
            label: Text("Scan Document"),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blue[700],
              padding: EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            ),
          ),
          SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _pickFromGallery,
            icon: Icon(Icons.photo_library),
            label: Text("Add from Gallery"),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              padding: EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            ),
          ),
          SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _openFileBrowser,
            icon: Icon(Icons.folder_open),
            label: Text("Browse Files"),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange,
              padding: EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            ),
          ),
        ],
      ),
    )
        : _buildScannedDocumentsList();
  }

  Widget _buildScannedDocumentsList() {
    return Column(
      children: [
        if (_isGeneratingPDF)
          LinearProgressIndicator(
            backgroundColor: Colors.blue[100],
            valueColor: AlwaysStoppedAnimation<Color>(Colors.blue),
          ),

        // Action Bar
        Container(
          padding: EdgeInsets.all(12),
          color: Colors.blue[50],
          child: Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _isGeneratingPDF ? null : exportPDFToStorage,
                  icon: _isGeneratingPDF
                      ? SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                      : Icon(Icons.picture_as_pdf, size: 18),
                  label: Text(_isGeneratingPDF ? "Generating..." : "Export PDF"),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _isGeneratingPDF ? Colors.grey : Colors.purple,
                  ),
                ),
              ),
              SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _openFileBrowser,
                  icon: Icon(Icons.folder_open, size: 18),
                  label: Text("Browse Files"),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.orange,
                  ),
                ),
              ),
            ],
          ),
        ),

        // Documents list
        Expanded(
          child: ListView.builder(
            itemCount: scannedImages.length,
            itemBuilder: (context, index) => _buildImageItem(index),
          ),
        ),
      ],
    );
  }

  Widget _buildImageItem(int index) {
    return Card(
      margin: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: 4,
      child: Column(
        children: [
          Stack(
            children: [
              InkWell(
                onTap: () => viewImage(scannedImages[index], index),
                child: Image.memory(
                  scannedImages[index],
                  height: 280,
                  width: double.infinity,
                  fit: BoxFit.cover,
                ),
              ),
              Positioned(
                top: 8,
                right: 8,
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.7),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    "${index + 1}/${scannedImages.length}",
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
          Padding(
            padding: EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isGeneratingPDF ? null : () => saveToGallery(scannedImages[index]),
                    icon: Icon(Icons.save_alt, size: 18),
                    label: Text("Save"),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.green[700],
                      side: BorderSide(color: Colors.green[700]!),
                    ),
                  ),
                ),
                SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isGeneratingPDF ? null : () => shareImage(scannedImages[index], index),
                    icon: Icon(Icons.share, size: 18),
                    label: Text("Share"),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.blue[700],
                      side: BorderSide(color: Colors.blue[700]!),
                    ),
                  ),
                ),
                SizedBox(width: 8),
                IconButton(
                  onPressed: _isGeneratingPDF ? null : () => deleteImage(index),
                  icon: Icon(Icons.delete, color: Colors.red),
                  tooltip: "Delete",
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// File Browser Page
class FileBrowserPage extends StatefulWidget {
  @override
  State<FileBrowserPage> createState() => _FileBrowserPageState();
}

class _FileBrowserPageState extends State<FileBrowserPage> {
  List<FileSystemEntity> _files = [];
  bool _isLoading = true;
  String _currentPath = "";
  List<String> _pathHistory = [];

  @override
  void initState() {
    super.initState();
    _loadFiles();
  }

  Future<void> _loadFiles() async {
    setState(() {
      _isLoading = true;
    });

    try {
      // Request storage permission
      final status = await Permission.storage.status;
      if (!status.isGranted) {
        final requested = await Permission.storage.request();
        if (!requested.isGranted) {
          _showError("Storage permission is required to browse files");
          return;
        }
      }

      Directory directory;
      if (_currentPath.isEmpty) {
        if (Platform.isAndroid) {
          directory = Directory("/storage/emulated/0");
          if (!await directory.exists()) {
            directory = await getExternalStorageDirectory() ?? await getApplicationDocumentsDirectory();
          }
        } else {
          directory = await getApplicationDocumentsDirectory();
        }
        _currentPath = directory.path;
      } else {
        directory = Directory(_currentPath);
      }

      List<FileSystemEntity> entities = await directory.list().toList();

      // Sort: directories first, then files
      entities.sort((a, b) {
        if (a is Directory && b is! Directory) return -1;
        if (a is! Directory && b is Directory) return 1;
        return a.path.compareTo(b.path);
      });

      setState(() {
        _files = entities;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
      });
      _showError("Failed to load files: $e");
    }
  }

  void _navigateToDirectory(String path) {
    _pathHistory.add(_currentPath);
    setState(() {
      _currentPath = path;
    });
    _loadFiles();
  }

  void _goBack() {
    if (_pathHistory.isNotEmpty) {
      setState(() {
        _currentPath = _pathHistory.removeLast();
      });
      _loadFiles();
    } else {
      Navigator.of(context).pop();
    }
  }

  bool _isImageFile(String path) {
    final ext = path.split('.').last.toLowerCase();
    return ['jpg', 'jpeg', 'png', 'gif', 'bmp', 'webp'].contains(ext);
  }

  bool _isPdfFile(String path) {
    final ext = path.split('.').last.toLowerCase();
    return ext == 'pdf';
  }

  void _openFile(FileSystemEntity file) async {
    if (file is Directory) {
      _navigateToDirectory(file.path);
    } else {
      final filePath = file.path;

      if (_isImageFile(filePath)) {
        // Open image in viewer
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => FileImageViewerPage(
              file: File(filePath),
            ),
          ),
        );
      } else if (_isPdfFile(filePath)) {
        // Open PDF
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => PdfViewerPage(
              file: File(filePath),
            ),
          ),
        );
      } else {
        _showError("Unsupported file format");
      }
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text("File Browser"),
        backgroundColor: Colors.blue[700],
        leading: IconButton(
          icon: Icon(Icons.arrow_back),
          onPressed: _goBack,
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh),
            onPressed: _loadFiles,
          ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator())
          : _files.isEmpty
          ? Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.folder_open, size: 80, color: Colors.grey[400]),
            SizedBox(height: 20),
            Text(
              "No Files Found",
              style: TextStyle(fontSize: 18, color: Colors.grey[600]),
            ),
            SizedBox(height: 10),
            Text(
              "This directory is empty",
              style: TextStyle(color: Colors.grey[500]),
            ),
          ],
        ),
      )
          : ListView.builder(
        itemCount: _files.length,
        itemBuilder: (context, index) {
          final file = _files[index];
          final isDirectory = file is Directory;
          final fileName = path.basename(file.path);

          return Card(
            margin: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: ListTile(
              leading: isDirectory
                  ? Icon(Icons.folder, color: Colors.orange)
                  : _isImageFile(file.path)
                  ? Icon(Icons.image, color: Colors.green)
                  : _isPdfFile(file.path)
                  ? Icon(Icons.picture_as_pdf, color: Colors.red)
                  : Icon(Icons.insert_drive_file, color: Colors.blue),
              title: Text(
                fileName,
                style: TextStyle(
                  fontWeight: isDirectory ? FontWeight.bold : FontWeight.normal,
                ),
              ),
              subtitle: isDirectory ? null : Text(_getFileSize(file)),
              trailing: isDirectory ? Icon(Icons.chevron_right) : null,
              onTap: () => _openFile(file),
              onLongPress: () => _showFileOptions(file),
            ),
          );
        },
      ),
    );
  }

  String _getFileSize(FileSystemEntity file) {
    if (file is File) {
      final size = file.lengthSync();
      if (size < 1024) {
        return '$size B';
      } else if (size < 1024 * 1024) {
        return '${(size / 1024).toStringAsFixed(1)} KB';
      } else {
        return '${(size / (1024 * 1024)).toStringAsFixed(1)} MB';
      }
    }
    return '';
  }

  void _showFileOptions(FileSystemEntity file) {
    showModalBottomSheet(
      context: context,
      builder: (context) => Container(
        padding: EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(Icons.share),
              title: Text("Share File"),
              onTap: () {
                Navigator.pop(context);
                _shareFile(file);
              },
            ),
            ListTile(
              leading: Icon(Icons.info),
              title: Text("File Info"),
              onTap: () {
                Navigator.pop(context);
                _showFileInfo(file);
              },
            ),
            if (file is File)
              ListTile(
                leading: Icon(Icons.delete, color: Colors.red),
                title: Text("Delete", style: TextStyle(color: Colors.red)),
                onTap: () {
                  Navigator.pop(context);
                  _deleteFile(file);
                },
              ),
          ],
        ),
      ),
    );
  }

  void _shareFile(FileSystemEntity file) async {
    try {
      await Share.shareXFiles(
        [XFile(file.path)],
        text: "Shared file: ${path.basename(file.path)}",
      );
    } catch (e) {
      _showError("Share failed: $e");
    }
  }

  void _showFileInfo(FileSystemEntity file) {
    final stat = file.statSync();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text("File Information"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("Name: ${path.basename(file.path)}"),
            SizedBox(height: 8),
            Text("Path: ${file.path}"),
            SizedBox(height: 8),
            Text("Size: ${_getFileSize(file)}"),
            SizedBox(height: 8),
            Text("Modified: ${stat.modified}"),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text("Close"),
          ),
        ],
      ),
    );
  }

  void _deleteFile(File file) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text("Delete File?"),
        content: Text("Are you sure you want to delete ${path.basename(file.path)}?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text("Cancel"),
          ),
          TextButton(
            onPressed: () {
              file.deleteSync();
              _loadFiles();
              Navigator.pop(context);
              _showError("File deleted");
            },
            child: Text("Delete", style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }
}

// File Image Viewer
class FileImageViewerPage extends StatelessWidget {
  final File file;

  const FileImageViewerPage({Key? key, required this.file}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black87,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          path.basename(file.path),
          style: TextStyle(color: Colors.white),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.share, color: Colors.white),
            onPressed: () async {
              try {
                await Share.shareXFiles(
                  [XFile(file.path)],
                  text: "Image: ${path.basename(file.path)}",
                );
              } catch (e) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text("Share failed: $e"),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            },
          ),
        ],
      ),
      body: Center(
        child: InteractiveViewer(
          panEnabled: true,
          minScale: 0.5,
          maxScale: 3.0,
          child: Image.file(
            file,
            fit: BoxFit.contain,
          ),
        ),
      ),
    );
  }
}

// PDF Viewer Page
class PdfViewerPage extends StatelessWidget {
  final File file;

  const PdfViewerPage({Key? key, required this.file}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(path.basename(file.path)),
        backgroundColor: Colors.blue[700],
        actions: [
          IconButton(
            icon: Icon(Icons.share),
            onPressed: () async {
              try {
                await Share.shareXFiles(
                  [XFile(file.path)],
                  text: "PDF: ${path.basename(file.path)}",
                );
              } catch (e) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text("Share failed: $e"),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            },
          ),
        ],
      ),
      body: PdfPreview(
        build: (format) => file.readAsBytes(),
      ),
    );
  }
}

// Keep your existing ImageViewerPage for scanned images
class ImageViewerPage extends StatelessWidget {
  final Uint8List image;
  final int index;
  final int totalImages;
  final VoidCallback onSave;

  const ImageViewerPage({
    Key? key,
    required this.image,
    required this.index,
    required this.totalImages,
    required this.onSave,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black87,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          "Image ${index + 1} of $totalImages",
          style: TextStyle(color: Colors.white),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.download, color: Colors.white),
            onPressed: onSave,
            tooltip: "Save to gallery",
          ),
          IconButton(
            icon: Icon(Icons.share, color: Colors.white),
            onPressed: () async {
              try {
                final tempDir = await getTemporaryDirectory();
                final file = File.fromUri(Uri.file('${tempDir.path}/scan_viewer_${DateTime.now().millisecondsSinceEpoch}.png'));
                await file.writeAsBytes(image);

                await Share.shareXFiles(
                  [XFile(file.path)],
                  text: "Scanned Document",
                );
              } catch (e) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text("Error sharing image: $e"),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            },
          ),
        ],
      ),
      body: Center(
        child: InteractiveViewer(
          panEnabled: true,
          minScale: 0.5,
          maxScale: 3.0,
          child: Image.memory(
            image,
            fit: BoxFit.contain,
          ),
        ),
      ),
    );
  }
}