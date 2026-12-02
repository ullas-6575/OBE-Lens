import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_app/workflow/course_pages.dart';
import 'package:my_app/workflow/exam_pages.dart';
import 'package:my_app/workflow/models.dart';
import 'support/workflow_fakes.dart';

void main() {
  Future<void> largeViewport(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
  }

  Future<void> showExamSave(WidgetTester tester) async {
    await tester.scrollUntilVisible(find.text('Save exam configuration'), 300,
        scrollable: find
            .descendant(
                of: find.byType(ListView), matching: find.byType(Scrollable))
            .first);
    await tester.pumpAndSettle();
  }

  testWidgets(
      'Admin adds more than four COs with optional statements and removes a CO',
      (tester) async {
    await largeViewport(tester);
    final repo = FakeWorkflowRepository();
    await tester.pumpWidget(MaterialApp(home: CourseEditor(repository: repo)));
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Course code'), 'CSE');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Course title'), 'Course');
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('3').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('2').last);
    await tester.pumpAndSettle();
    expect(find.byType(Checkbox), findsNothing);
    for (var i = 0; i < 6; i++) {
      await tester.tap(find.text('Add CO'));
      await tester.pumpAndSettle();
    }
    final statement = find.byKey(const ValueKey('CO5-statement'));
    await tester.enterText(statement, 'Design a solution');
    final table = tester.widget<DataTable>(find.byType(DataTable));
    expect(table.columns.skip(3).map((column) => (column.label as Text).data),
        programOutcomeCodes);
    await tester.tap(find.byType(Checkbox).at(4 * 12));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Remove CO2'));
    await tester.pumpAndSettle();
    expect(
        tester.widget<TextFormField>(statement).controller?.text ??
            tester.widget<TextFormField>(statement).initialValue,
        'Design a solution');
    await tester.tap(find.text('Save course'));
    await tester.pumpAndSettle();
    final course = repo.courseRows.single;
    expect(repo.offeringRows.single.year, '3');
    expect(repo.offeringRows.single.term, '2');
    expect(course.outcomeCodes, ['CO1', 'CO3', 'CO4', 'CO5', 'CO6']);
    expect(course.outcomes.first.description, isEmpty);
    final co5 = course.outcomes.firstWhere((outcome) => outcome.code == 'CO5');
    expect(co5.description, 'Design a solution');
    expect(co5.pos, ['PO(a)']);

    await tester.pumpWidget(MaterialApp(
        key: UniqueKey(),
        home: CourseEditor(repository: repo, course: course)));
    await tester.pumpAndSettle();
    expect(find.text('Design a solution'), findsOneWidget);
    expect(find.byTooltip('Remove CO6'), findsOneWidget);
    expect(find.byTooltip('Remove CO2'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Exam dropdowns list only this course COs and save a CO above four',
      (tester) async {
    await largeViewport(tester);
    const course =
        Course(id: 'course', code: 'CSE', title: 'Course', outcomes: [
      CourseOutcome('CO2', '', []),
      CourseOutcome('CO6', '', []),
    ]);
    const exam = Exam(
        id: 'exam',
        offeringId: 'offering',
        name: 'Final',
        requiredGroups: ['1-4'],
        questions: [QuestionMapping('1', 'a', 'CO6', 10)]);
    final repo = FakeWorkflowRepository();
    await tester.pumpWidget(MaterialApp(
        home: ExamEditor(repository: repo, course: course, exam: exam)));
    await tester.pumpAndSettle();
    final dropdowns = find.byType(DropdownButton<String>);
    for (final dropdown
        in tester.widgetList<DropdownButton<String>>(dropdowns)) {
      expect(dropdown.items!.map((item) => item.value), ['CO2', 'CO6']);
    }
    expect(tester.widget<DropdownButton<String>>(dropdowns.first).value, 'CO6');
    expect(tester.widget<DropdownButton<String>>(dropdowns.at(1)).value, 'CO2');
    await showExamSave(tester);
    await tester.tap(find.text('Save exam configuration'));
    await tester.pumpAndSettle();
    expect(repo.examRows.single.questions.single.co, 'CO6');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Exam without course COs has empty dropdowns and cannot save',
      (tester) async {
    await largeViewport(tester);
    await tester.pumpWidget(MaterialApp(
        home: ExamEditor(
            repository: FakeWorkflowRepository(),
            course: const Course(id: '', code: '', title: ''),
            exam: sampleExam)));
    await tester.pumpAndSettle();
    expect(find.textContaining('Ask an admin to add course outcomes'),
        findsOneWidget);
    final dropdown = tester.widget<DropdownButton<String>>(
        find.byType(DropdownButton<String>).first);
    expect(dropdown.items, isEmpty);
    expect(dropdown.value, isNull);
    await showExamSave(tester);
    expect(
        tester
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Save exam configuration'))
            .onPressed,
        isNull);
    expect(tester.takeException(), isNull);
  });
}
