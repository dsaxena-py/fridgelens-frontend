import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meallens/data/api.dart';
import 'package:meallens/data/models.dart';

import 'fakes.dart';
import 'helpers.dart';

const signedIn = {'onboarding_seen': true};

Future<FakeAuth> _auth() async {
  final auth = FakeAuth();
  await auth.signIn('cook@example.com', 'correct-horse');
  return auth;
}

/// The page's vertical list, not the text fields' own scrollables.
Finder get _page => find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first;

Future<void> _openSettings(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Settings').first);
  await tester.pumpAndSettle();
}

Future<void> _openNameDialog(WidgetTester tester) async {
  await _openSettings(tester);
  final row = find.text('Your name');
  await tester.scrollUntilVisible(row, 120, scrollable: _page);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
}

Finder get _field => find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField));

FilledButton _save(WidgetTester tester) =>
    tester.widget<FilledButton>(find.descendant(of: find.byType(AlertDialog), matching: find.byType(FilledButton)));

Future<void> _tapSave(WidgetTester tester) async {
  await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.byType(FilledButton)));
  await tester.pumpAndSettle();
}

FakeApi _api({String? name}) => FakeApi()
  ..stock('egg', daysLeft: 10)
  ..profileStored = Profile(id: 'user-1', email: 'cook@example.com', displayName: name);

void main() {
  testWidgets('setting a name saves it trimmed, and the fridge greets you by it', (tester) async {
    final api = _api();
    await pumpApp(tester, prefs: signedIn, auth: await _auth(), api: api);
    expect(find.textContaining('Hi,'), findsNothing, reason: 'no name, no greeting');

    await _openNameDialog(tester);
    expect(tester.widget<TextField>(_field).controller!.text, isEmpty);
    expect(_save(tester).onPressed, isNull, reason: 'nothing to save yet');
    await tester.enterText(_field, '  Sam Rivera ');
    await tester.pumpAndSettle();
    await _tapSave(tester);

    expect(api.namesSent, ['Sam Rivera']);
    expect(find.text('Saved. Hi, Sam Rivera!'), findsOneWidget);
    expect(find.text('Sam Rivera'), findsOneWidget, reason: 'shown on the Settings row');
    expect(find.text('cook@example.com'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Hi, Sam Rivera'), findsOneWidget);
  });

  testWidgets('the stored name is shown and can be removed', (tester) async {
    final api = _api(name: 'Sam');
    await pumpApp(tester, prefs: signedIn, auth: await _auth(), api: api);
    expect(find.text('Hi, Sam'), findsOneWidget);

    await _openNameDialog(tester);
    expect(tester.widget<TextField>(_field).controller!.text, 'Sam');
    await tester.enterText(_field, '   ');
    await tester.pumpAndSettle();
    await _tapSave(tester);

    expect(api.namesSent, [null], reason: 'blank clears it');
    expect(find.text('Name removed'), findsOneWidget);
    expect(find.text('Not set'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.textContaining('Hi,'), findsNothing);
  });

  testWidgets('Cancel, or the same name again, sends nothing', (tester) async {
    final api = _api(name: 'Sam');
    await pumpApp(tester, prefs: signedIn, auth: await _auth(), api: api);
    await _openNameDialog(tester);
    await tester.enterText(_field, 'Sam ');
    await tester.pumpAndSettle();
    expect(_save(tester).onPressed, isNull, reason: 'the same name once trimmed');
    await tester.enterText(_field, 'Alex');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(api.namesSent, isEmpty);
    expect(find.text('Sam'), findsOneWidget);
  });

  testWidgets('names are kept to the 60 characters the server allows', (tester) async {
    final api = _api();
    await pumpApp(tester, prefs: signedIn, auth: await _auth(), api: api);
    await _openNameDialog(tester);
    await tester.enterText(_field, 'A' * 75);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(_field).controller!.text, hasLength(60));
    expect(find.text('60/60'), findsOneWidget);
  });

  testWidgets('a failed save keeps the dialog open and says why', (tester) async {
    final api = _api();
    await pumpApp(tester, prefs: signedIn, auth: await _auth(), api: api);
    await _openNameDialog(tester);
    api.profileError = ApiException('MealLens is having trouble right now. Try again in a moment.');
    await tester.enterText(_field, 'Sam');
    await tester.pumpAndSettle();
    await _tapSave(tester);
    expect(find.text('MealLens is having trouble right now. Try again in a moment.'), findsOneWidget);
    expect(tester.widget<TextField>(_field).controller!.text, 'Sam');
    expect(_save(tester).onPressed, isNotNull, reason: 'can try again');

    api.profileError = null;
    await _tapSave(tester);
    expect(find.text('Saved. Hi, Sam!'), findsOneWidget);
  });

  testWidgets('if the profile will not load, the fridge still works without a greeting', (tester) async {
    final api = _api()..profileError = ApiException("We couldn't reach MealLens. Check the server address in Settings.");
    await pumpApp(tester, prefs: signedIn, auth: await _auth(), api: api);
    expect(find.text('Egg'), findsOneWidget);
    expect(find.textContaining('Hi,'), findsNothing);
    await _openSettings(tester);
    await tester.scrollUntilVisible(find.text("Couldn't load your name"), 120, scrollable: _page);
    expect(find.text("Couldn't load your name"), findsOneWidget);
  });

  for (final b in Brightness.values) {
    testWidgets('the name fits a small phone with large text (${b.name})', (tester) async {
      final api = _api(name: 'Alexandria Montgomery-Fairweather');
      await pumpApp(tester, prefs: signedIn, auth: await _auth(), api: api, size: const Size(320, 568), textScale: 1.6, brightness: b);
      expect(find.text('Hi, Alexandria Montgomery-Fairweather'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _openNameDialog(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Save'), findsOneWidget);
    });
  }
}
