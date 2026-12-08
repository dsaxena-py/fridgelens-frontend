import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meallens/data/api.dart';
import 'package:meallens/data/models.dart';
import 'package:meallens/widgets/common.dart';

import 'fakes.dart';
import 'helpers.dart';

const signedIn = {'onboarding_seen': true};

Future<FakeAuth> _auth() async {
  final auth = FakeAuth();
  await auth.signIn('cook@example.com', 'correct-horse');
  return auth;
}

IngredientRef _ref(String slug) {
  final c = catalog.firstWhere((c) => c.slug == slug);
  return IngredientRef(id: c.id, slug: c.slug, name: c.name);
}

Detection _det(int id, String slug, {String review = 'pending', String? correctedTo, double confidence = 0.9}) => Detection(
      id: id,
      ingredient: _ref(slug),
      confidence: confidence,
      box: Box(0.1 * id, 0.3, 0.1 * id + 0.2, 0.6),
      needsCheck: confidence < 0.5,
      review: review,
      correctedIngredient: correctedTo == null ? null : _ref(correctedTo),
    );

Scan _scan(String id, String status, DateTime at, List<Detection> detections, {String? error}) => Scan(
      id: id,
      status: status,
      imageWidth: 300,
      imageHeight: 400,
      errorMessage: error,
      createdAt: at,
      confirmedAt: status == 'confirmed' ? at : null,
      detections: detections,
    );

final _now = DateTime.now();

FakeApi _withScans() => FakeApi()
  ..scanBook.addAll([
    _scan('s-new', 'awaiting_review', _now, [_det(1, 'egg'), _det(2, 'milk', confidence: 0.4)]),
    _scan('s-done', 'confirmed', _now.subtract(const Duration(days: 1)), [
      _det(1, 'egg', review: 'accepted'),
      _det(2, 'tomato', review: 'relabeled', correctedTo: 'onion'),
      _det(3, 'milk', review: 'rejected'),
    ]),
    _scan('s-bad', 'failed', _now.subtract(const Duration(days: 9)), const [], error: "We couldn't read that photo."),
  ]);

Future<void> _openHistory(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Scan history'));
  await tester.pumpAndSettle();
}

Future<void> _openCookedTab(WidgetTester tester) async {
  await tester.tap(find.text('Recipes'));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Cooked')); // the tab bar scrolls on narrow screens
  await tester.pumpAndSettle();
  await tester.tap(find.text('Cooked'));
  await tester.pumpAndSettle();
}

void main() {
  group('scan history', () {
    testWidgets('with no scans, it suggests scanning', (tester) async {
      await pumpApp(tester, prefs: signedIn, auth: await _auth());
      await _openHistory(tester);
      expect(find.text('No scans yet'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Scan ingredients'), findsOneWidget);
    });

    testWidgets('lists scans newest first, with their state and what was found', (tester) async {
      await pumpApp(tester, prefs: signedIn, auth: await _auth(), api: _withScans());
      await _openHistory(tester);
      expect(find.text(whenText(_now)), findsOneWidget);
      expect(find.text('Not checked yet'), findsOneWidget);
      expect(find.text('Added to fridge'), findsOneWidget);
      expect(find.text("Couldn't be read"), findsOneWidget);
      expect(find.text('2 ingredients found'), findsOneWidget);
      expect(find.text('3 ingredients found'), findsOneWidget);
      expect(find.text('No ingredients found'), findsOneWidget);
      final titles = [for (final s in _withScans().scanBook) find.text(whenText(s.createdAt!))];
      expect(tester.getTopLeft(titles[0]).dy, lessThan(tester.getTopLeft(titles[1]).dy));
      expect(tester.getTopLeft(titles[1]).dy, lessThan(tester.getTopLeft(titles[2]).dy));
    });

    testWidgets('a checked scan shows what happened to each ingredient', (tester) async {
      await pumpApp(tester, prefs: signedIn, auth: await _auth(), api: _withScans());
      await _openHistory(tester);
      await tester.tap(find.text('Added to fridge'));
      await tester.pumpAndSettle();
      expect(find.text('Added to your fridge'), findsOneWidget); // the egg
      expect(find.text('Onion'), findsOneWidget, reason: 'shown under the name it was corrected to');
      expect(find.text('Added. We had guessed tomato'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Not added'), 120, scrollable: find.byType(Scrollable).last);
      expect(find.text('Milk'), findsOneWidget);
      expect(find.text('Check and add to fridge'), findsNothing);
      expect(find.textContaining('added by hand'), findsOneWidget);
    });

    testWidgets('an unchecked scan can be finished from the history', (tester) async {
      final app = await pumpApp(tester, prefs: signedIn, auth: await _auth(), api: _withScans());
      await _openHistory(tester);
      await tester.tap(find.text('Not checked yet'));
      await tester.pumpAndSettle();
      expect(find.text("You haven't checked this scan yet, so nothing from it is in your fridge."), findsOneWidget);

      await tester.tap(find.text('Check and add to fridge'));
      await tester.pumpAndSettle();
      expect(find.textContaining('We found 2 ingredients'), findsOneWidget, reason: 'the usual review screen');
      expect(tester.takeException(), isNull, reason: 'no local photo: the server copy is used');

      // Answer the uncertain milk with "yes", then confirm.
      await tester.scrollUntilVisible(find.text('Yes'), 120, scrollable: find.byType(Scrollable).last);
      await tester.tap(find.text('Yes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm inventory'));
      await tester.pumpAndSettle();
      expect(app.api.confirmed.single.scanId, 's-new');
      expect(app.api.fridge.map((f) => f.ingredient.slug), containsAll(['egg', 'milk']));

      await _openHistory(tester);
      expect(find.text('Not checked yet'), findsNothing);
      expect(find.text('Added to fridge'), findsNWidgets(2));
    });

    testWidgets('a failed scan says why', (tester) async {
      await pumpApp(tester, prefs: signedIn, auth: await _auth(), api: _withScans());
      await _openHistory(tester);
      await tester.tap(find.text("Couldn't be read"));
      await tester.pumpAndSettle();
      expect(find.text("We couldn't read that photo."), findsOneWidget);
      expect(find.text('What we found'), findsNothing);
    });

    testWidgets('a photo that will not load is replaced by a note', (tester) async {
      final api = FakeApi()
        ..scanBook.add(Scan(
          id: 's-photo', status: 'confirmed', imageUrl: 'https://storage.invalid/expired.jpg', imageWidth: 300, imageHeight: 400,
          createdAt: _now, detections: [_det(1, 'egg', review: 'accepted')]));
      await pumpApp(tester, prefs: signedIn, auth: await _auth(), api: api);
      await _openHistory(tester);
      await tester.tap(find.text('Added to fridge'));
      await tester.pumpAndSettle();
      expect(find.text("The photo couldn't be loaded."), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a failed load offers a retry', (tester) async {
      final api = _withScans()..historyError = ApiException("We couldn't reach MealLens. Check the server address in Settings.");
      await pumpApp(tester, prefs: signedIn, auth: await _auth(), api: api);
      await _openHistory(tester);
      expect(find.text("We couldn't reach MealLens. Check the server address in Settings."), findsOneWidget);
      api.historyError = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Added to fridge'), findsOneWidget);
    });
  });

  group('cooking history', () {
    testWidgets('starts empty', (tester) async {
      await pumpApp(tester, prefs: signedIn, auth: await _auth());
      await _openCookedTab(tester);
      expect(find.text('Nothing cooked yet'), findsOneWidget);
    });

    testWidgets('lists what was cooked, when and the rating', (tester) async {
      final api = FakeApi();
      api.cookingBook.addAll([
        CookingEntry(id: 2, recipe: recipeBook[1].summary, cookedAt: _now, rating: 4),
        CookingEntry(id: 1, recipe: recipeBook[0].summary, cookedAt: _now.subtract(const Duration(days: 20))),
      ]);
      await pumpApp(tester, prefs: signedIn, auth: await _auth(), api: api);
      await _openCookedTab(tester);
      expect(find.text('Cooked today · rated 4 of 5'), findsOneWidget);
      expect(find.text('Cooked on ${dayText(_now.subtract(const Duration(days: 20)))}'), findsOneWidget);
      await tester.tap(find.text('Tomato Omelette'));
      await tester.pumpAndSettle();
      expect(find.text('I cooked this'), findsOneWidget, reason: 'opens the recipe');
    });

    testWidgets('"I cooked this" adds to it straight away', (tester) async {
      final api = FakeApi()
        ..stock('egg')
        ..stock('tomato');
      await pumpApp(tester, prefs: signedIn, auth: await _auth(), api: api);
      await _openCookedTab(tester);
      expect(find.text('Nothing cooked yet'), findsOneWidget);

      await tester.tap(find.text('For your fridge'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tomato Omelette'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('I cooked this'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('5 of 5'));
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cooked'));
      await tester.pumpAndSettle();
      expect(find.text('Cooked today · rated 5 of 5'), findsOneWidget);
    });
  });

  for (final b in Brightness.values) {
    testWidgets('history fits a small phone with large text (${b.name})', (tester) async {
      final api = _withScans()..cookingBook.add(CookingEntry(id: 1, recipe: recipeBook[2].summary, cookedAt: _now, rating: 3));
      await pumpApp(tester, prefs: signedIn, auth: await _auth(), api: api, size: const Size(320, 568), textScale: 1.6, brightness: b);
      await _openHistory(tester);
      await tester.tap(find.text('Added to fridge'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await _openCookedTab(tester);
      expect(find.textContaining('rated 3 of 5'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
