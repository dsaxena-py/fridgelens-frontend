import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meallens/data/api.dart';
import 'package:meallens/features/fridge/edit_item_sheet.dart';

import 'fakes.dart';
import 'helpers.dart';

const signedIn = {'onboarding_seen': true};

Future<FakeAuth> _auth() async {
  final auth = FakeAuth();
  await auth.signIn('cook@example.com', 'correct-horse');
  return auth;
}

Future<void> _open(WidgetTester tester, String name) async {
  await tester.tap(find.text(name));
  await tester.pumpAndSettle();
}

Finder get _field => find.byType(TextField);

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(_field, text);
  await tester.pumpAndSettle();
}

Future<void> _tapIn(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

FilledButton _save(WidgetTester tester) => tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'));

bool _selected(WidgetTester tester, String label) => tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, label)).selected;

void main() {
  group('reading an amount', () {
    test('accepts the ways people write amounts', () {
      expect(parseAmount('2'), 2);
      expect(parseAmount(' 1.5 '), 1.5);
      expect(parseAmount('1,5'), 1.5);
      expect(parseAmount('.5'), 0.5);
      expect(parseAmount('3/4'), 0.75);
      expect(parseAmount('1 1/2'), 1.5);
      expect(parseAmount('½'), 0.5);
      expect(parseAmount('1½'), 1.5);
      expect(parseAmount('1/3'), 0.33, reason: 'kept to the 2 decimals the server stores');
    });

    test('rejects what is not a number', () {
      for (final s in ['', 'a', '1/0', '1..2', '/2', '1/2/3']) {
        expect(parseAmount(s), isNull, reason: '"$s"');
      }
    });

    test('writes amounts back plainly', () {
      expect(amountText(2), '2');
      expect(amountText(1.5), '1.5');
      expect(amountText(0.25), '0.25');
    });
  });

  testWidgets('changing the amount saves exactly that and shows it on the fridge', (tester) async {
    final api = FakeApi()..stock('egg', daysLeft: 10, quantity: 2, unit: 'piece');
    await pumpApp(tester, prefs: signedIn, auth: await _auth(), api: api);
    expect(find.textContaining('2 pieces'), findsOneWidget);

    await _open(tester, 'Egg');
    expect(tester.widget<TextField>(_field).controller!.text, '2');
    expect(_selected(tester, 'pieces'), isTrue);
    expect(_save(tester).onPressed, isNull, reason: 'nothing changed yet');

    await _tapIn(tester, find.byTooltip('More'));
    await _tapIn(tester, find.byTooltip('More'));
    await _type(tester, '6');
    await _tapIn(tester, find.widgetWithText(FilledButton, 'Save'));

    expect(api.patches.single.body, {'quantity': 6.0, 'unit': 'piece'}, reason: 'the date was not touched, so not sent');
    expect(find.text('Egg updated'), findsOneWidget);
    expect(find.textContaining('6 pieces'), findsOneWidget);
  });

  testWidgets("an item with no amount starts on the ingredient's usual unit", (tester) async {
    final api = FakeApi()..stock('milk', daysLeft: 5);
    await pumpApp(tester, prefs: signedIn, auth: await _auth(), api: api);
    await _open(tester, 'Milk');
    expect(tester.widget<TextField>(_field).controller!.text, isEmpty);
    expect(_selected(tester, 'ml'), isTrue);

    await _type(tester, '1 1/2');
    await _tapIn(tester, find.widgetWithText(ChoiceChip, 'L'));
    await _tapIn(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(api.patches.single.body, {'quantity': 1.5, 'unit': 'l'});
    expect(find.textContaining('1½ L'), findsOneWidget);
  });

  testWidgets('the steps suit the unit', (tester) async {
    final api = FakeApi()..stock('tomato', quantity: 200, unit: 'g');
    await pumpApp(tester, prefs: signedIn, auth: await _auth(), api: api);
    await _open(tester, 'Tomato');
    await _tapIn(tester, find.byTooltip('More'));
    expect(tester.widget<TextField>(_field).controller!.text, '250');
    await _tapIn(tester, find.widgetWithText(ChoiceChip, 'cups'));
    await _type(tester, '1.3');
    await _tapIn(tester, find.byTooltip('More'));
    expect(tester.widget<TextField>(_field).controller!.text, '1.5', reason: 'lands on a quarter cup');
    await _type(tester, '0.25');
    expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.remove_rounded)).onPressed, isNull,
        reason: 'cannot go to nothing with −');
  });

  testWidgets('emptying the amount clears it, unit and all', (tester) async {
    final api = FakeApi()..stock('onion', quantity: 3, unit: 'piece');
    await pumpApp(tester, prefs: signedIn, auth: await _auth(), api: api);
    await _open(tester, 'Onion');
    await _type(tester, '');
    await _tapIn(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(api.patches.single.body, {'quantity': null, 'unit': null});
    expect(find.textContaining('pieces'), findsNothing);
    expect(api.fridge.single.quantity, isNull);
  });

  testWidgets('amounts that cannot be saved say why and block Save', (tester) async {
    final api = FakeApi()..stock('egg', quantity: 2, unit: 'piece');
    await pumpApp(tester, prefs: signedIn, auth: await _auth(), api: api);
    await _open(tester, 'Egg');
    await _type(tester, '0');
    expect(find.text('Enter more than 0, or leave it empty'), findsOneWidget);
    expect(_save(tester).onPressed, isNull);
    await _type(tester, '1/0');
    expect(find.text('Enter a number, like 2, 1.5 or 1/2'), findsOneWidget);
    await _type(tester, '2000000');
    expect(find.text('That is more than MealLens can store'), findsOneWidget);
    expect(_save(tester).onPressed, isNull);
    await _type(tester, '3');
    expect(_save(tester).onPressed, isNotNull);
  });

  testWidgets('the best-before date is in the same sheet, and only it is sent when only it changes', (tester) async {
    final api = FakeApi()..stock('egg', daysLeft: 10, quantity: 2, unit: 'piece');
    await pumpApp(tester, prefs: signedIn, auth: await _auth(), api: api);
    await tester.tap(find.byTooltip('More for Egg'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Change amount or date'));
    await tester.pumpAndSettle();

    await _tapIn(tester, find.text('Clear'));
    expect(find.widgetWithText(ListTile, 'Not set'), findsOneWidget);
    await _tapIn(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(api.patches.single.body, {'expires_at': null});
    expect(find.textContaining('Best before'), findsNothing);
    expect(find.textContaining('2 pieces'), findsOneWidget);
  });

  testWidgets('a failed save keeps the sheet open and says why', (tester) async {
    final api = FakeApi()
      ..stock('egg', quantity: 2, unit: 'piece')
      ..patchError = ApiException('MealLens is having trouble right now. Try again in a moment.');
    await pumpApp(tester, prefs: signedIn, auth: await _auth(), api: api);
    await _open(tester, 'Egg');
    await _type(tester, '4');
    await _tapIn(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(find.text('MealLens is having trouble right now. Try again in a moment.'), findsOneWidget);
    expect(tester.widget<TextField>(_field).controller!.text, '4');
    expect(_save(tester).onPressed, isNotNull, reason: 'can try again');

    api.patchError = null;
    await _tapIn(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(find.text('Egg updated'), findsOneWidget);
  });

  for (final b in Brightness.values) {
    testWidgets('the amount sheet fits a small phone with large text (${b.name})', (tester) async {
      final api = FakeApi()..stock('leafy_greens', daysLeft: 2, quantity: 1, unit: 'piece');
      await pumpApp(tester, prefs: signedIn, auth: await _auth(), api: api, size: const Size(320, 568), textScale: 1.6, brightness: b);
      await _open(tester, 'Leafy greens');
      await _type(tester, '150');
      await _tapIn(tester, find.widgetWithText(ChoiceChip, 'g'));
      expect(tester.takeException(), isNull);
      await _tapIn(tester, find.widgetWithText(FilledButton, 'Save'));
      expect(api.patches.single.body, {'quantity': 150.0, 'unit': 'g'});
      expect(tester.takeException(), isNull);
    });
  }
}
