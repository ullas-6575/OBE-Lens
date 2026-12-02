@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_app/workflow/export_file.dart';
import 'package:web/web.dart' as web;

@JS('Object.defineProperty')
external void defineProperty(
    JSObject target, JSString name, JSObject descriptor);

@JS('Promise.resolve')
external JSPromise<JSAny?> resolve(JSAny? value);

@JS('Promise.reject')
external JSPromise<JSAny?> reject(JSAny? error);

class DownloadPicker extends FilePicker {
  int downloads = 0;
  Uint8List? data;
  @override
  Future<String?> saveFile({
    String? dialogTitle,
    String? fileName,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Uint8List? bytes,
    bool lockParentWindow = false,
  }) async {
    downloads++;
    data = bytes;
    return null;
  }
}

void main() {
  late JSAny? originalPicker;
  late DownloadPicker download;
  late BuildContext context;
  var calls = 0, closes = 0, aborts = 0;
  String? suggestedName;
  Uint8List? written;
  var cancel = false, failWrite = false;
  final data = Uint8List.fromList([0, 1, 127, 255]);

  void activation(bool active) => defineProperty(
      web.window.navigator,
      'userActivation'.toJS,
      {
        'configurable': true,
        'value': {'isActive': active}
      }.jsify() as JSObject);

  Future<void> open(WidgetTester tester) =>
      tester.pumpWidget(MaterialApp(home: Builder(builder: (value) {
        context = value;
        return const SizedBox();
      })));

  Future<void> finishExport(WidgetTester tester, Future<void> pending) async {
    var done = false;
    Object? failure;
    StackTrace? trace;
    pending.then((_) => done = true, onError: (Object error, StackTrace stack) {
      failure = error;
      trace = stack;
      done = true;
    });
    for (var attempt = 0; attempt < 100 && !done; attempt++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    expect(done, isTrue, reason: 'Browser save did not complete');
    if (failure != null) Error.throwWithStackTrace(failure!, trace!);
  }

  Future<void> save() => exportFile(context, data,
      name: 'report.xls',
      mimeType: 'application/vnd.ms-excel',
      title: 'Report');

  setUp(() {
    originalPicker = web.window.getProperty<JSAny?>('showSaveFilePicker'.toJS);
    download = DownloadPicker();
    FilePicker.platform = download;
    calls = closes = aborts = 0;
    suggestedName = null;
    written = null;
    cancel = failWrite = false;
    activation(false);
    final stream = JSObject();
    stream['write'] = ((JSUint8Array bytes) {
      if (failWrite) {
        return reject(web.DOMException('Disk full', 'QuotaExceededError'));
      }
      written = bytes.toDart;
      return resolve(null);
    }).toJS;
    stream['close'] = (() {
      closes++;
      return resolve(null);
    }).toJS;
    stream['abort'] = (() {
      aborts++;
      return resolve(null);
    }).toJS;
    final handle = JSObject();
    handle['createWritable'] = (() => resolve(stream)).toJS;
    web.window.setProperty(
        'showSaveFilePicker'.toJS,
        ((JSObject options) {
          calls++;
          suggestedName =
              options.getProperty<JSString>('suggestedName'.toJS).toDart;
          return cancel
              ? reject(web.DOMException('Cancelled', 'AbortError'))
              : resolve(handle);
        }).toJS);
  });

  tearDown(() {
    if (originalPicker == null) {
      web.window.delete('showSaveFilePicker'.toJS);
    } else {
      web.window.setProperty('showSaveFilePicker'.toJS, originalPicker);
    }
    web.window.navigator.delete('userActivation'.toJS);
  });

  testWidgets('A fresh gesture opens Save As and writes the selected file',
      (tester) async {
    await open(tester);
    activation(true);
    await tester.runAsync(save);
    expect(calls, 1);
    expect(suggestedName, 'report.xls');
    expect(written, data);
    expect(closes, 1);
    expect(download.downloads, 0);
  });

  testWidgets('Expired activation asks for a new click before opening Save As',
      (tester) async {
    await open(tester);
    final pending = save();
    await tester.pumpAndSettle();
    expect(calls, 0);
    await tester.tap(find.text('Choose location'));
    await finishExport(tester, pending);
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(written, data);
    expect(closes, 1);
  });

  testWidgets('Cancelling the system picker writes and downloads nothing',
      (tester) async {
    await open(tester);
    activation(true);
    cancel = true;
    await tester.runAsync(save);
    expect(written, isNull);
    expect(closes, 0);
    expect(download.downloads, 0);
  });

  testWidgets('A failed write aborts and propagates the error', (tester) async {
    await open(tester);
    activation(true);
    failWrite = true;
    await tester.runAsync(() => expectLater(save(), throwsA(anything)));
    expect(closes, 0);
    expect(aborts, 1);
    expect(download.downloads, 0);
  });

  testWidgets(
      'Unsupported browsers explain the download folder and allow cancel',
      (tester) async {
    await open(tester);
    web.window.delete('showSaveFilePicker'.toJS);
    var pending = save();
    await tester.pumpAndSettle();
    expect(find.textContaining('Ask where to save each file'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await finishExport(tester, pending);
    await tester.pumpAndSettle();
    expect(download.downloads, 0);
    pending = save();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Download'));
    await finishExport(tester, pending);
    await tester.pumpAndSettle();
    expect(download.downloads, 1);
    expect(download.data, data);
    expect(calls, 0);
  });
}
