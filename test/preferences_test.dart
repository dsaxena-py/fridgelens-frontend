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

Future<void> _openPreferences(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Settings').first);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Food preferences'));
  await tester.pumpAndSettle();
}

Future<void> _tapChip(WidgetTester tester, String label) async {
  final chip = find.widgetWithText(FilterChip, label);
  await tester.scrollUntilVisible(chip, 120, scrollable: find.byType(Scrollable).last);
  await tester.ensureVisible(chip);
  await tester.pumpAndSettle();
  final before = tester.widget<FilterChip>(chip).selected;
  await tester.tap(chip);
  await tester.pumpAndSettle();
  expect(tester.widget<FilterChip>(chip).selected, !before, reason: '"$label" should toggle');
}

FilledButton _saveButton(WidgetTester tester) =>
    tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save preferences'));

void main() {
  testWidgets('choosing a diet and an allergy saves exactly those, keeping the other settings', (tester) async {
    final app = await pumpApp(tester, prefs: signedIn, auth: await _auth());
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('No diet or allergy filters'), findsOneWidget);

    await tester.tap(find.text('Food preferences'));
    await tester.pumpAndSettle();
    expect(_saveButton(tester).onPressed, isNull, reason: 'nothing to save yet');

    await _tapChip(tester, 'Vegetarian');
    await _tapChip(tester, 'Peanuts');
    await _tapChip(tester, 'Milk');
    await _tapChip(tester, 'Milk'); // changed their mind
    await tester.tap(find.text('Save preferences'));
    await tester.pumpAndSettle();

    expect(app.api.preferencesSent, hasLength(1));
    expect(app.api.preferencesSent.single.toJson(), {
      'dietary_tags': ['vegetarian'],
      'excluded_allergens': ['peanut'],
      'nutrition_goal': 'high_protein', // stored by the server, not shown here: sent back unchanged
      'daily_kcal_target': 2200,
      'assume_staples': true,
    });
    expect(find.text('Preferences saved. Your recipe matches are updated.'), findsOneWidget);
    expect(find.text('Vegetarian · no peanuts'), findsOneWidget, reason: 'back on Settings, with the summary');
  });

  testWidgets('the screen opens with what the server has', (tester) async {
    final api = FakeApi()
      ..preferencesStored = const FoodPreferences(dietaryTags: {'vegan', 'gluten_free'}, excludedAllergens: {'sesame', 'soy'});
    await pumpApp(tester, prefs: signedIn, auth: await _auth(), api: api);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Vegan, gluten-free · no soy or sesame'), findsOneWidget);
    await tester.tap(find.text('Food preferences'));
    await tester.pumpAndSettle();
    bool selected(String label) => tester.widget<FilterChip>(find.widgetWithText(FilterChip, label)).selected;
    expect(selected('Vegan'), isTrue);
    expect(selected('Gluten-free'), isTrue);
    expect(selected('Vegetarian'), isFalse);
    expect(selected('Sesame'), isTrue);
    expect(selected('Soy'), isTrue);
    expect(selected('Peanuts'), isFalse);
  });

  testWidgets('saved filters change the matches, which say what they are filtered by', (tester) async {
    final api = FakeApi()
      ..stock('tomato')
      ..stock('bell_pepper');
    await pumpApp(tester, prefs: signedIn, auth: await _auth(), api: api);
    await tester.tap(find.text('Recipes'));
    await tester.pumpAndSettle();
    expect(find.text('Tomato Omelette'), findsOneWidget);
    expect(find.text('Change'), findsNothing, reason: 'no filters, no filter line');

    await _openPreferences(tester);
    await _tapChip(tester, 'Vegan');
    await tester.tap(find.text('Save preferences'));
    await tester.pumpAndSettle();
    await tester.pageBack(); // Settings → recipes
    await tester.pumpAndSettle();

    expect(find.text('Pasta Primavera'), findsOneWidget);
    expect(find.text('Tomato Omelette'), findsNothing);
    expect(find.text('Greek Salad'), findsNothing);
    expect(find.text('Only: vegan'), findsOneWidget);
    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    expect(find.text('Hide recipes that contain:'), findsOneWidget);
  });

  testWidgets('when the filters hide every match, the empty state says so', (tester) async {
    final api = FakeApi()
      ..stock('egg')
      ..preferencesStored = const FoodPreferences(dietaryTags: {'vegan'});
    await pumpApp(tester, prefs: signedIn, auth: await _auth(), api: api);
    await tester.tap(find.text('Recipes'));
    await tester.pumpAndSettle();
    expect(find.text('No matches with your preferences'), findsOneWidget);
    expect(find.textContaining('Showing only: vegan.'), findsOneWidget);
    await tester.tap(find.text('Change food preferences'));
    await tester.pumpAndSettle();
    expect(find.text('Save preferences'), findsOneWidget);
  });

  testWidgets('leaving with unsaved changes asks first', (tester) async {
    final app = await pumpApp(tester, prefs: signedIn, auth: await _auth());
    await _openPreferences(tester);
    await _tapChip(tester, 'Fish');

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Discard your changes?'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilterChip>(find.widgetWithText(FilterChip, 'Fish')).selected, isTrue);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.text('Server address'), findsOneWidget, reason: 'back on Settings');
    expect(find.text('No diet or allergy filters'), findsOneWidget);
    expect(app.api.preferencesSent, isEmpty);
  });

  testWidgets('a failed save keeps the choices and says why', (tester) async {
    final api = FakeApi()..preferencesError = ApiException('MealLens is having trouble right now. Try again in a moment.');
    await pumpApp(tester, prefs: signedIn, auth: await _auth(), api: api);
    await _openPreferences(tester);
    await _tapChip(tester, 'Eggs');
    await tester.tap(find.text('Save preferences'));
    await tester.pumpAndSettle();
    expect(find.text('MealLens is having trouble right now. Try again in a moment.'), findsOneWidget);
    expect(tester.widget<FilterChip>(find.widgetWithText(FilterChip, 'Eggs')).selected, isTrue);
    expect(_saveButton(tester).onPressed, isNotNull, reason: 'can try again');
  });

  for (final b in Brightness.values) {
    testWidgets('preferences fit a small phone with large text (${b.name})', (tester) async {
      await pumpApp(tester, prefs: signedIn, auth: await _auth(), size: const Size(320, 568), textScale: 1.6, brightness: b);
      await _openPreferences(tester);
      await _tapChip(tester, 'Tree nuts');
      await _tapChip(tester, 'Sesame');
      expect(tester.takeException(), isNull);
      expect(_saveButton(tester).onPressed, isNotNull);
    });
  }
}
