import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_app/widgets/logout_button.dart';
import 'package:my_app/workflow/ui.dart';

void main() {
  testWidgets('Logout is labeled and visible at the top of a narrow page',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
        home: LogoutScope(
            onLogout: () async {},
            child: const WorkflowPage(
                title: 'Course and exam configuration', children: []))));
    final button = find.byWidgetPredicate((widget) => widget is FilledButton);
    expect(button, findsOneWidget);
    expect(find.text('Logout'), findsOneWidget);
    expect(find.byIcon(Icons.logout), findsOneWidget);
    final bounds = tester.getRect(button);
    expect(bounds.right, lessThanOrEqualTo(320));
    expect(bounds.top, lessThan(60));
    expect(bounds.height, greaterThanOrEqualTo(48));
    final colors = Theme.of(tester.element(button)).colorScheme;
    expect(
        tester.widget<FilledButton>(button).style!.backgroundColor!.resolve({}),
        colors.error);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Logout prevents repeated requests and allows retry after failure',
      (tester) async {
    var calls = 0;
    final completion = Completer<void>();
    await tester.pumpWidget(MaterialApp(
        home: LogoutScope(
            onLogout: () async {
              calls++;
              if (calls == 1) await completion.future;
            },
            child: const WorkflowPage(title: 'Page', children: []))));
    await tester.tap(find.text('Logout'));
    await tester.pump();
    final busy = find.byWidgetPredicate((widget) => widget is FilledButton);
    expect(find.text('Logging out…'), findsOneWidget);
    expect(tester.widget<FilledButton>(busy).onPressed, isNull);
    expect(calls, 1);
    completion.completeError(StateError('Network unavailable'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not log out. Please try again.'),
        findsOneWidget);
    expect(find.text('Page'), findsOneWidget);
    expect(find.text('Logout'), findsOneWidget);
    await tester.tap(find.text('Logout'));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(tester.takeException(), isNull);
  });
}
