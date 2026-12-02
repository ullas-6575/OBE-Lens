import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_app/workflow/export_file.dart';
import 'package:my_app/workflow/report_export.dart';
import 'package:my_app/workflow/results_excel_export.dart';
import 'support/workflow_fakes.dart';

class SavePicker extends FilePicker {
  String? path, name, title;
  List<String>? extensions;
  Uint8List? data;
  Object? failure;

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
    name = fileName;
    title = dialogTitle;
    extensions = allowedExtensions;
    data = bytes;
    if (failure != null) throw failure!;
    if (path != null) await File(path!).writeAsBytes(bytes!);
    return path;
  }
}

void main() {
  for (final platform in [
    TargetPlatform.android,
    TargetPlatform.iOS,
    TargetPlatform.linux,
    TargetPlatform.windows,
    TargetPlatform.macOS,
  ]) {
    testWidgets(
        '$platform saves Excel to the chosen path; cancel writes nothing',
        (tester) async {
      await tester.runAsync(() async {
        debugDefaultTargetPlatformOverride = platform;
        final picker = SavePicker();
        FilePicker.platform = picker;
        final directory = await Directory.systemTemp.createTemp('export-test-');
        addTearDown(() async {
          debugDefaultTargetPlatformOverride = null;
          await directory.delete(recursive: true);
        });
        late BuildContext context;
        await tester.pumpWidget(MaterialApp(home: Builder(builder: (value) {
          context = value;
          return const SizedBox();
        })));
        picker.path = '${directory.path}/chosen-name.xls';
        await const SaveReportExporter().export(context, 'CSE3200 - Final', [
          ['Course', 'CSE3200'],
          ['Roll no', 'CO1', 'CO2', 'CO3', 'CO4'],
          ['001', '1', '0', '1', '0'],
          ['CO', 'Eligible', 'Attained', 'Attainment %', 'Level'],
          ['CO1', '1', '1', '100', 'Level 4'],
          ['PO', 'Contribution %', 'Level'],
          ['PO(a)', '100', 'Level 4'],
        ]);
        final workbook = await File(picker.path!).readAsString();
        expect(RegExp('<Worksheet ').allMatches(workbook).length, 4);
        expect(workbook, contains('<Data ss:Type="String">001</Data>'));
        expect(picker.name, 'CSE3200 - Final-attainment.xls');
        expect(picker.title, 'Save CSE3200 - Final');
        expect(picker.extensions, ['xls']);
        expect(picker.data, isNotEmpty);
        picker.path = null;
        await exportFile(context, Uint8List(0),
            name: 'cancel.xls',
            mimeType: 'application/vnd.ms-excel',
            title: 'Report');
        expect(directory.listSync().length, 1);
        debugDefaultTargetPlatformOverride = null;
      });
    });
  }

  testWidgets('Student results use the same Save As picker', (tester) async {
    final picker = SavePicker();
    FilePicker.platform = picker;
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (value) {
      context = value;
      return const SizedBox();
    })));
    await saveResultsExcel(context, 'CSE3200/Final', sampleExam, []);
    expect(picker.name, 'CSE3200_Final-results.xls');
    expect(picker.extensions, ['xls']);
    expect(String.fromCharCodes(picker.data!),
        contains('<Worksheet ss:Name="Results">'));
  });

  testWidgets('Save failures propagate so the screen can show an error',
      (tester) async {
    final picker = SavePicker()
      ..failure = PlatformException(code: 'WRITE_FAILED');
    FilePicker.platform = picker;
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (value) {
      context = value;
      return const SizedBox();
    })));
    await expectLater(
        exportFile(context, Uint8List.fromList([1, 2]),
            name: 'report.xls',
            mimeType: 'application/vnd.ms-excel',
            title: 'Report'),
        throwsA(isA<PlatformException>()));
  });
}
