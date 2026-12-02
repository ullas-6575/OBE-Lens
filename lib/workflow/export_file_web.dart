import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

@JS('window.showSaveFilePicker')
external JSPromise<web.FileSystemFileHandle> _showSaveFilePicker(
    JSObject options);

Future<void> exportFile(BuildContext context, Uint8List bytes,
    {required String name,
    required String mimeType,
    required String title}) async {
  final canChoose =
      web.window.has('showSaveFilePicker') && web.window.isSecureContext;

  Future<void> save() async {
    if (!canChoose) {
      await FilePicker.platform.saveFile(fileName: name, bytes: bytes);
      return;
    }
    web.FileSystemFileHandle handle;
    try {
      handle = await _showSaveFilePicker({
        'suggestedName': name,
        'types': [
          {
            'description': 'Excel spreadsheet',
            'accept': {
              mimeType: ['.${name.split('.').last}']
            },
          }
        ],
      }.jsify() as JSObject)
          .toDart;
    } catch (error) {
      if ((error as JSObject).getProperty<JSString?>('name'.toJS)?.toDart ==
          'AbortError') return;
      rethrow;
    }
    final stream = await handle.createWritable().toDart;
    try {
      await stream.write(bytes.toJS).toDart;
      await stream.close().toDart;
    } catch (_) {
      await stream.abort().toDart;
      rethrow;
    }
  }

  if (canChoose && web.window.navigator.userActivation.isActive) {
    await save();
    return;
  }
  if (!context.mounted) return;
  // Report freshness checks may outlast the browser's original user gesture.
  Future<void>? saving;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text('Save $title'),
      content: Text(canChoose
          ? 'Choose a folder and file name for $name.'
          : 'This browser uses its download settings to choose the folder for '
              '$name. Enable “Ask where to save each file” in your browser '
              'settings to choose a folder for each download.'),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel')),
        FilledButton(
            onPressed: () {
              saving = save();
              Navigator.pop(dialogContext, true);
            },
            child: Text(canChoose ? 'Choose location' : 'Download')),
      ],
    ),
  );
  if (confirmed == true) await saving;
}
