import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/widgets.dart';

Future<void> exportFile(BuildContext context, Uint8List bytes,
    {required String name,
    required String mimeType,
    required String title}) async {
  await FilePicker.platform.saveFile(
    dialogTitle: 'Save $title',
    fileName: name,
    type: FileType.custom,
    allowedExtensions: [name.split('.').last],
    bytes: bytes,
  );
}
