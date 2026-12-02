import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_app/workflow/course_pages.dart';
import 'package:my_app/workflow/exam_pages.dart';
import 'package:my_app/workflow/models.dart';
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

  testWidgets('Admin cannot enter an offering exam page', (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: OfferingPage(
            repository: seededRepository(),
            course: sampleCourse,
            offering: sampleOffering,
            isAdmin: true)));
    await tester.pumpAndSettle();
    expect(find.text('Add exam'), findsNothing);
    expect(find.text('Final'), findsNothing);
    expect(find.text('Scan'), findsNothing);
    expect(find.textContaining('Only assigned teachers'), findsOneWidget);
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
