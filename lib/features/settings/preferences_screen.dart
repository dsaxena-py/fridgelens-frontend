import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models.dart';
import '../../state/providers.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';

/// "Vegetarian, gluten-free · no peanuts or milk", or null when nothing is set.
String? preferencesSummary(FoodPreferences p) {
  final diet = [
    for (final e in dietLabels.entries)
      if (p.dietaryTags.contains(e.key)) e.value,
  ];
  final avoid = [
    for (final e in allergenLabels.entries)
      if (p.excludedAllergens.contains(e.key)) e.value.toLowerCase(),
  ];
  final parts = [
    if (diet.isNotEmpty) [diet.first, ...diet.skip(1).map((d) => d.toLowerCase())].join(', '),
    if (avoid.isNotEmpty) 'no ${_orList(avoid)}',
  ];
  if (parts.isEmpty) return null;
  final text = parts.join(' · ');
  return text[0].toUpperCase() + text.substring(1);
}

String _orList(List<String> items) =>
    items.length == 1 ? items.first : '${items.sublist(0, items.length - 1).join(', ')} or ${items.last}';

/// Diet and allergen filters for the recipes matched to the fridge.
class PreferencesScreen extends ConsumerWidget {
  const PreferencesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => switch (ref.watch(preferencesProvider)) {
    AsyncData(:final value) => _PreferencesForm(saved: value),
    AsyncError(:final error) => Scaffold(
      appBar: AppBar(title: const Text('Food preferences')),
      body: ErrorView(error: error, onRetry: () => ref.invalidate(preferencesProvider)),
    ),
    _ => Scaffold(
      appBar: AppBar(title: const Text('Food preferences')),
      body: const Center(child: CircularProgressIndicator()),
    ),
  };
}

class _PreferencesForm extends ConsumerStatefulWidget {
  const _PreferencesForm({required this.saved});

  final FoodPreferences saved;

  @override
  ConsumerState<_PreferencesForm> createState() => _PreferencesFormState();
}

class _PreferencesFormState extends ConsumerState<_PreferencesForm> {
  late FoodPreferences _draft = widget.saved;
  bool _saving = false;
  String? _error;

  bool get _changed => _draft != widget.saved;

  void _toggle(Set<String> current, String value, bool on, FoodPreferences Function(Set<String>) apply) => setState(() {
    _error = null;
    _draft = apply(on ? {...current, value} : ({...current}..remove(value)));
  });

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(preferencesProvider.notifier).save(_draft);
      if (!mounted) return;
      showMessage(context, 'Preferences saved. Your recipe matches are updated.');
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _confirmDiscard() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard your changes?'),
        content: const Text("Your food preferences haven't been saved."),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Keep editing')),
          TextButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Discard')),
        ],
      ),
    );
    if (discard == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    Widget chips(Map<String, String> labels, Set<String> selected, FoodPreferences Function(Set<String>) apply) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.screen),
      child: Wrap(
        spacing: Space.sm,
        runSpacing: Space.sm,
        children: [
          for (final e in labels.entries)
            FilterChip(
              label: Text(e.value),
              selected: selected.contains(e.key),
              onSelected: _saving ? null : (on) => _toggle(selected, e.key, on, apply),
            ),
        ],
      ),
    );

    return PopScope(
      canPop: !_changed || _saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmDiscard();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Food preferences')),
        body: ListView(
          padding: const EdgeInsets.only(bottom: Space.xxl),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.screen, Space.md, Space.screen, 0),
              child: Text('These decide which recipes are matched to your fridge.', style: muted),
            ),
            const SectionHeader('Diet'),
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.screen, 0, Space.screen, Space.md),
              child: Text('Only show recipes that are all of these:', style: muted),
            ),
            chips(dietLabels, _draft.dietaryTags, (s) => _draft.copyWith(dietaryTags: s)),
            const SectionHeader('Allergies'),
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.screen, 0, Space.screen, Space.md),
              child: Text('Hide recipes that contain:', style: muted),
            ),
            chips(allergenLabels, _draft.excludedAllergens, (s) => _draft.copyWith(excludedAllergens: s)),
            const SizedBox(height: Space.lg),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: Space.screen),
              child: InlineBanner(
                icon: Icons.info_outline_rounded,
                text:
                    "Recipes are checked against their ingredient lists, not the packaging of what you buy. "
                    'With a serious allergy, always read the label.',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: Space.md),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.screen),
                child: InlineBanner(text: _error!, isError: true),
              ),
            ],
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Space.screen, Space.sm, Space.screen, Space.md),
            child: FilledButton(
              onPressed: _changed && !_saving ? _save : null,
              child: _saving
                  ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Save preferences'),
            ),
          ),
        ),
      ),
    );
  }
}
