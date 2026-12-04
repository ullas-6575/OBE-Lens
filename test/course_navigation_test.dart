import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_app/workflow/course_pages.dart';
import 'package:my_app/workflow/exam_pages.dart';
import 'package:my_app/workflow/models.dart';
import 'package:my_app/workflow/report_page.dart';
import 'package:my_app/workflow/scan_pages.dart';
import 'support/workflow_fakes.dart';

void main() {
  testWidgets(
      'Admin course page only offers course setup and teacher assignment',
      (tester) async {
    final repo = seededRepository();
    await tester.pumpWidget(
        MaterialApp(home: CourseListPage(repository: repo, isAdmin: true)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CSE3200 · Software Engineering'));
    await tester.pumpAndSettle();
    expect(find.text('Assign teacher'), findsOneWidget);
    expect(find.text('Add year / term offering'), findsNothing);
    expect(find.text('Final'), findsNothing);
    expect(find.text('Add exam'), findsNothing);
    expect(find.text('Scan'), findsNothing);
    await tester.tap(find.text('Assign teacher'));
    await tester.pumpAndSettle();
    expect(find.byType(AssignmentPage), findsOneWidget);
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    expect(repo.assigned, ['teacher']);
    expect(repo.offeringRows, [sampleOffering]);
    expect(repo.examRows, [sampleExam]);
  });

  testWidgets(
      'Admin can view exam results and attainment without editing or deleting',
      (tester) async {
    final repo = seededRepository()
      ..resultRows.add({
        'id': 'r1',
        'exam_id': sampleExam.id,
        'roll_no': '2107001',
        'table_type': '1-4',
        'marks': {
          '1': {'a': '8', 'b': 'N/A', 'c': 'N/A', 'd': 'N/A', 'e': 'N/A', 'f': 'N/A', 'g': 'N/A'},
        },
        'selected_questions': ['1'],
        'grand_total': 8,
        'revision': 1,
      });
    await tester.pumpWidget(MaterialApp(
        home: OfferingPage(
            repository: repo,
            course: sampleCourse,
            offering: sampleOffering,
            isAdmin: true)));
    await tester.pumpAndSettle();
    expect(find.text('Add exam'), findsNothing);
    expect(find.text('Scan'), findsNothing);
    expect(find.text('Final'), findsOneWidget);
    expect(find.text('View results'), findsOneWidget);
    expect(find.text('View attainment'), findsOneWidget);

    await tester.tap(find.text('View results'));
    await tester.pumpAndSettle();
    expect(find.byType(ExamResultsPage), findsOneWidget);
    expect(find.text('2107001'), findsOneWidget);
    expect(find.byTooltip('Delete student results'), findsNothing);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('View attainment'));
    await tester.pumpAndSettle();
    expect(find.byType(ReportPage), findsOneWidget);
  });

  testWidgets('Admin can search courses by course ID', (tester) async {
    final repo = seededRepository()
      ..courseRows.add(const Course(
          id: 'c2', code: 'CSE 3109', title: 'Database Systems'));
    await tester.pumpWidget(
        MaterialApp(home: CourseListPage(repository: repo, isAdmin: true)));
    await tester.pumpAndSettle();
    expect(find.text('CSE3200 · Software Engineering'), findsOneWidget);
    expect(find.text('CSE 3109 · Database Systems'), findsOneWidget);
    await tester.enterText(
        find.widgetWithText(TextField, 'Search by course ID'), '3109');
    await tester.pumpAndSettle();
    expect(find.text('CSE3200 · Software Engineering'), findsNothing);
    expect(find.text('CSE 3109 · Database Systems'), findsOneWidget);
  });

  testWidgets('Teacher can delete an exam and a student result row',
      (tester) async {
    final repo = seededRepository()
      ..resultRows.add({
        'id': 'r1',
        'exam_id': sampleExam.id,
        'roll_no': '2107001',
        'table_type': '1-4',
        'marks': {
          '1': {'a': '8', 'b': 'N/A', 'c': 'N/A', 'd': 'N/A', 'e': 'N/A', 'f': 'N/A', 'g': 'N/A'},
        },
        'selected_questions': ['1'],
        'grand_total': 8,
        'revision': 1,
      });
    await tester.pumpWidget(MaterialApp(
        home: ExamResultsPage(
            repository: repo,
            course: sampleCourse,
            offering: sampleOffering,
            exam: sampleExam)));
    await tester.pumpAndSettle();
    expect(find.text('2107001'), findsOneWidget);
    await tester.tap(find.byTooltip('Delete student results'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete results'));
    await tester.pumpAndSettle();
    expect(repo.resultRows, isEmpty);
    expect(find.text('No saved results for this exam.'), findsOneWidget);

    await tester.pumpWidget(MaterialApp(
        home: ExamPage(
            repository: repo,
            course: sampleCourse,
            offering: sampleOffering,
            exam: sampleExam)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete exam'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete exam'));
    await tester.pumpAndSettle();
    expect(repo.examRows, isEmpty);
  });

  test('Course saves keep the existing fixed offering', () async {
    final repo = seededRepository();
    await repo.saveCourse(
        id: sampleCourse.id,
        code: sampleCourse.code,
        title: 'Updated',
        outcomes: sampleCourse.outcomes,
        archived: false,
        year: '3',
        term: '2');
    expect(repo.offeringRows, [sampleOffering]);
    expect(repo.examRows, [sampleExam]);
  });

  testWidgets(
      'Teacher opens exams directly without visiting the offerings page',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: CourseListPage(repository: seededRepository(), isAdmin: false)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CSE3200 · Software Engineering'));
    await tester.pumpAndSettle();
    expect(find.byType(OfferingPage), findsOneWidget);
    expect(find.byType(CoursePage), findsNothing);
    expect(find.text('Final'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Assigned courses'), findsOneWidget);
    expect(find.textContaining('· Offerings'), findsNothing);
  });

  testWidgets('Multiple offerings open their own exams from the assigned list',
      (tester) async {
    final repo = seededRepository()
      ..offeringRows.add(const Offering('second', 'course', '3', '2'))
      ..examRows.add(const Exam(
          id: 'second-exam',
          offeringId: 'second',
          name: 'Second offering exam'));
    await tester.pumpWidget(
        MaterialApp(home: CourseListPage(repository: repo, isAdmin: false)));
    await tester.pumpAndSettle();
    expect(find.text('CSE3200 · Software Engineering'), findsNWidgets(2));
    await tester.tap(find.text('3 · 2'));
    await tester.pumpAndSettle();
    expect(find.text('Second offering exam'), findsOneWidget);
    expect(find.text('Final'), findsNothing);
    expect(find.byType(CoursePage), findsNothing);
    final page = tester.widget<OfferingPage>(find.byType(OfferingPage));
    expect(page.offering.id, 'second');
  });

  testWidgets(
      'Exam configuration uses Level 1 to Level 4 and hides the explanations',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: ExamEditor(
            repository: seededRepository(),
            course: sampleCourse,
            exam: sampleExam)));
    await tester.pumpAndSettle();
    final scrollable = find
        .descendant(
            of: find.byType(ListView), matching: find.byType(Scrollable))
        .first;
    for (var index = 0; index < 4; index++) {
      final field = find.widgetWithText(
          TextFormField, 'Level ${index + 1} minimum attainment (%)');
      await tester.scrollUntilVisible(field, 250, scrollable: scrollable);
      expect(tester.widget<TextFormField>(field).controller!.text,
          '${AttainmentPolicy.defaultLevelBounds[index]}');
    }
    await tester.scrollUntilVisible(find.text('Save exam configuration'), 250,
        scrollable: scrollable);
    expect(find.textContaining('L4 applies above'), findsNothing);
    expect(find.textContaining('For each student, CO = 1'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
