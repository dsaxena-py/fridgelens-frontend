# MealLens app

Flutter app for Android and iOS. It follows the MealLens brand guidelines: the Mist & Eucalyptus
and Graphite Mint themes, Nunito Sans (Regular 400 and Medium 500 only), the Plate Focus mark,
soft rounded shapes and calm, reduced-motion-aware animation.

**Built so far:**

- **Step 1:** native launch screen and app icon, splash screen, three onboarding pages, and
  sign-in / create account with Supabase Auth (email and password).
- **Step 2:** the fridge (use-soon items first, labelled freshness, add by hand, best-before
  dates, swipe to remove with undo), scanning (camera with corner markers, or a gallery photo),
  the review screen (boxes on the photo; confirm, change or remove each item; uncertain items
  ask a question that must be answered; add what was missed), and Settings (server address
  with a connection test, appearance, sign out).
- **Step 3:** recipes. A bottom bar switches between Fridge and Recipes. Recipes has three
  views: **For your fridge** (ranked by ingredient match, with what is missing), **Browse**
  (search and meal-type filters) and **Saved**. The recipe detail shows a "you have X of Y"
  indicator, ingredients marked in-fridge / missing / pantry staple, estimated nutrition per
  serving and steps, with save and **I cooked this** (optional rating, optionally taking the
  main ingredients out of the fridge). A confirmed scan offers a "See recipes" link.
- **Step 4:** food preferences (Settings → Food preferences): diet filters (vegetarian, vegan,
  gluten-free, dairy-free, high protein, low carb; a recipe must carry every one chosen) and
  allergies to hide (milk, eggs, gluten, soy, peanuts, tree nuts, fish, shellfish, sesame).
  They filter **For your fridge**, which then says what it is filtered by and links back to
  them; Browse and Saved are not filtered. The backend's other preference fields (nutrition goal,
  daily calories, assume pantry staples) are not shown and are sent back unchanged.
- **Step 5:** history. **Scan history** (the clock icon on the fridge screen) lists every scan,
  newest first, with its state (added to fridge, not checked yet, couldn't be read) and how many
  ingredients were found. A scan opens to its photo with boxes and what happened to each
  ingredient (added, added under another name, not added). A scan that was never checked can be
  finished from there, through the usual review screen. Recipes has a fourth tab, **Cooked**:
  everything marked "I cooked this", newest first, with the day and rating.
- **Step 6:** amounts. Tap a fridge item (or **Change amount or date** in its menu) to set how
  much there is: type it (2, 1.5, 1/2 and ½ all work) or use − and +, which step by a sensible
  amount for the unit (50 g, half a litre, a quarter cup, one piece). Units are the backend's:
  pieces, g, kg, ml, L, cups, tbsp, tsp, cloves, slices and pinches; a new amount starts on the
  ingredient's usual unit. Leave the field empty to stop tracking the amount. The best-before
  date is in the same sheet, and only what changed is sent.
- **Step 7:** your name. Settings → Account → **Your name** sets what MealLens calls you (up to
  60 characters; empty removes it). The name given at sign-up is already there. The fridge
  says "Hi, <name>" above the list; if the profile can't be loaded, it just leaves that out.

## Run it

1. Install Flutter 3.47 (stable) and set up an Android device or emulator, or Xcode for iOS.
2. Copy `config.example.json` to `config.json` and fill in:
   - `SUPABASE_URL`: `https://<project-ref>.supabase.co`
   - `SUPABASE_PUBLISHABLE_KEY`: Supabase dashboard → Project Settings → API Keys. Use the
     publishable key (or the legacy anon key). It is safe in the app; RLS protects the data.
     **Never** put the service-role key here.
   - `API_BASE_URL`: the backend on your laptop, e.g. `http://192.168.1.20:8000`. You can also
     change it in the app under Settings, which is easier when the laptop's address changes.
3. Run:
   ```bash
   flutter pub get
   flutter run --dart-define-from-file=config.json
   ```

`config.json` is git-ignored.

### Talking to the backend on your laptop

1. Start the backend with `--host 0.0.0.0` (see the backend README).
2. Put the phone and laptop on the same Wi-Fi network.
3. In the app, open Settings (the sliders icon on the fridge screen), enter
   `http://<laptop address>:8000` and tap **Save and test connection**.

The app is allowed to use plain `http` for this: `usesCleartextTraffic` on Android, and
`NSAllowsArbitraryLoads` on iOS. Both are development settings to remove before a store release.
On the Android emulator the laptop is `http://10.0.2.2:8000`. The emulator has no real camera,
so use **Gallery** there.

### Email confirmation

Supabase asks new users to confirm their email by default. The app handles that: it tells
people to check their inbox, then sign in. For quicker testing, turn it off in Authentication →
Sign In / Providers → Email → **Confirm email**.

## Project layout

```
lib/
  main.dart, app.dart        start-up: splash while Supabase starts, then the router
  router.dart                signed out → onboarding (first time) or sign-in; signed in → home
  config.dart                build-time settings from config.json
  theme/                     brand tokens (colours, spacing, radii) and the Material theme
  widgets/logo.dart          Plate Focus mark (drawn in code) and the horizontal lockup
  data/auth.dart             Supabase Auth, with friendly error messages
  state/providers.dart       Riverpod providers: settings, auth, backend, fridge
  data/api.dart              backend client with friendly error messages
  features/                  splash, onboarding, auth, fridge, scan (camera, review), history, recipes, settings
assets/
  google_fonts/              Nunito Sans Regular and Medium, bundled (no runtime downloads)
  brand/                     launch-screen and icon images
tool/
  render_brand_assets_test.dart   renders assets/brand/*.png from the logo painter
  screenshots_test.dart           renders every screen, light and dark, for review
```

## Tests

```bash
flutter analyze
flutter test test/
```

The widget tests use a fake backend and camera. They cover:

- **Step 1:** start-up (splash, slow start, retry, missing settings), every onboarding path,
  form validation, sign-in errors, the email-confirmation path and sign-out.
- **Step 2:** the empty and filled fridge, adding by hand, removing with undo, and the full scan
  review (yes/no on uncertain items, changing, removing, adding missed items, and exactly what
  is sent to the backend). Also nothing found, a failed scan, an upload error, and the server
  address check.
- **Step 3:** empty and no-match states, ranking and match wording, the recipe detail (match
  summary, ingredients, nutrition, steps), save and unsave, cooking with and without taking
  ingredients out, browse filters and search, and matches updating when the fridge changes.
- **Step 4:** saving exactly the chosen diet and allergy filters while keeping the hidden
  fields, opening with the stored choices, matches filtered and labelled after saving, the
  no-match state when filters hide everything, the discard prompt for unsaved changes, and a
  failed save.
- **Step 5:** the scan list (empty, order, states and counts), a checked scan's outcome for each
  ingredient, finishing an unchecked scan from the history, a failed scan, a photo that won't
  load, a failed load with retry; the Cooked tab empty, listed with day and rating, and updated
  straight after "I cooked this".
- **Step 6:** reading typed amounts, saving only the changed fields, the ingredient's usual
  unit for a new amount, steps per unit, clearing an amount, amounts the server would refuse,
  the best-before date on its own, and a failed save.
- **Step 7:** setting a name (trimmed) and the fridge greeting, removing it, Cancel and an
  unchanged name sending nothing, the 60-character limit, a failed save, and a profile that
  won't load.

They also check light and dark mode and large text on a small phone.

### Contract test

`test/contract/` runs the app's real HTTP client against a running backend: search, upload a
photo, confirm, the 409 on a second confirm, add, set and clear a best-before date, set,
change and clear an amount (and the 422 for 0), remove, set and clear the profile name (and
the 422 over 60 characters),
the scan history (the confirmed scan listed first, each detection's answer remembered),
recommendations, browsing, recipe detail, save and unsave, "I cooked this" and the cooking
history, food preferences
(a vegan filter leaves only vegan matches; the original preferences are restored), and an invalid token.
It also checks that the app's "you have X of Y" count agrees with the server's match score. It is skipped unless these are set:

```bash
MEALLENS_API_URL=http://127.0.0.1:8000 MEALLENS_TOKEN=<a Supabase access token> \
MEALLENS_PHOTO=path/to/fridge.jpg flutter test test/contract
```

## Brand assets

The launch screen and app icon come from the same painter as the in-app logo. After changing the
mark:

```bash
flutter test tool/render_brand_assets_test.dart
dart run flutter_native_splash:create
dart run flutter_launcher_icons
```

To look at every screen in both themes: `flutter test tool/screenshots_test.dart --update-goldens`,
then open `tool/screenshots/`.

Nunito Sans is licensed under the SIL Open Font License 1.1.
