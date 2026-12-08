import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../data/models.dart';
import '../../state/providers.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';

/// The backend's `measure_unit` values, in the order people reach for them.
const measureUnits = ['piece', 'g', 'kg', 'ml', 'l', 'cup', 'tbsp', 'tsp', 'clove', 'slice', 'pinch'];

/// What a unit is called on its chip: "pieces" rather than "piece" when there is more than one.
String unitLabel(String unit, double? quantity) =>
    formatAmount(quantity != null && quantity > 1 ? 2 : 1, unit).substring(2); // the word formatAmount uses

/// Reads what people type for an amount: "2", "1.5", "1,5", "3/4", "1 1/2", "½" and "1½".
/// Null when it isn't a number. Rounded to the 2 decimals the server keeps.
double? parseAmount(String text) {
  var s = text.trim().replaceAll(',', '.');
  const glyphs = {'¼': ' 1/4', '½': ' 1/2', '¾': ' 3/4', '⅓': ' 1/3', '⅔': ' 2/3'};
  glyphs.forEach((g, f) => s = s.replaceAll(g, f));
  final m = RegExp(r'^(?:(\d+(?:\.\d+)?)|(?:(\d+)\s+)?(\d+)\s*/\s*(\d+)|(\.\d+))$').firstMatch(s.trim());
  if (m == null) return null;
  double v;
  if (m[1] != null) {
    v = double.parse(m[1]!);
  } else if (m[5] != null) {
    v = double.parse('0${m[5]}');
  } else {
    final den = int.parse(m[4]!);
    if (den == 0) return null;
    v = int.parse(m[2] ?? '0') + int.parse(m[3]!) / den;
  }
  return (v * 100).roundToDouble() / 100;
}

/// An amount as it goes back into the text field: "2", "1.5", "0.25".
String amountText(double q) =>
    q == q.roundToDouble() ? q.toInt().toString() : q.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '');

/// How far the − and + buttons move the amount in [unit].
double stepFor(String unit) => switch (unit) {
      'g' || 'ml' => 50,
      'kg' || 'l' => 0.5,
      'cup' => 0.25,
      _ => 1,
    };

/// Opens the sheet to change how much of [item] there is, and its best-before date.
Future<void> showEditItemSheet(BuildContext context, InventoryItem item) async {
  final message = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useRootNavigator: true, // over the bottom bar, like a dialog
    builder: (_) => EditItemSheet(item: item),
  );
  if (message != null && context.mounted) showMessage(context, message);
}

class EditItemSheet extends ConsumerStatefulWidget {
  const EditItemSheet({super.key, required this.item});

  final InventoryItem item;

  @override
  ConsumerState<EditItemSheet> createState() => _EditItemSheetState();
}

class _EditItemSheetState extends ConsumerState<EditItemSheet> {
  static const _max = 999999.99; // numeric(8,2) on the server

  late final _amount = TextEditingController(text: widget.item.quantity == null ? '' : amountText(widget.item.quantity!));
  late String _unit = widget.item.unit ?? widget.item.ingredient.defaultUnit;
  late DateTime? _expires = widget.item.expiresAt;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  /// The amount typed, null when the field is empty; [_amountError] says if it can't be saved.
  double? get _quantity => parseAmount(_amount.text);

  String? get _amountError {
    if (_amount.text.trim().isEmpty) return null;
    final q = _quantity;
    if (q == null) return 'Enter a number, like 2, 1.5 or 1/2';
    if (q <= 0) return 'Enter more than 0, or leave it empty';
    if (q > _max) return 'That is more than MealLens can store';
    return null;
  }

  bool get _changed {
    final item = widget.item;
    final q = _amount.text.trim().isEmpty ? null : _quantity;
    final sameDay = _expires == null ? item.expiresAt == null : item.expiresAt != null && DateUtils.isSameDay(_expires, item.expiresAt);
    return q != item.quantity || (q != null && _unit != item.unit) || !sameDay;
  }

  void _step(int direction) {
    final step = stepFor(_unit);
    final now = _quantity ?? 0;
    // Land on a multiple of the step, so 1.3 cups + ¼ is 1.5, not 1.55.
    final next = direction > 0 ? ((now / step).floor() + 1) * step : ((now / step).ceil() - 1) * step;
    if (next <= 0 || next > _max) return;
    setState(() => _amount.text = amountText(next));
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final first = now.subtract(const Duration(days: 30));
    final initial = _expires ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(first) ? first : initial,
      firstDate: first,
      lastDate: now.add(const Duration(days: 365)),
      helpText: 'Best before',
    );
    if (picked != null) setState(() => _expires = picked);
  }

  Future<void> _save() async {
    final name = widget.item.ingredient.name;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(inventoryProvider.notifier).edit(
            widget.item,
            quantity: _amount.text.trim().isEmpty ? null : _quantity,
            unit: _unit,
            expiresAt: _expires,
          );
      if (mounted) Navigator.of(context).pop('$name updated');
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final item = widget.item;
    final error = _amountError;
    final q = _amount.text.trim().isEmpty ? null : _quantity;
    final canStepDown = q != null && q - stepFor(_unit) > 0;

    return SafeArea(
      child: Padding(
        // Keeps the Save button above the keyboard.
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(Space.screen, 0, Space.screen, Space.lg),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(item.ingredient.name, style: theme.textTheme.titleLarge),
            const SizedBox(height: Space.xs),
            Text('How much you have helps you plan. Leave it empty if you don\'t want to track it.', style: muted),
            const SizedBox(height: Space.lg),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              IconButton.outlined(
                tooltip: 'Less',
                onPressed: canStepDown ? () => _step(-1) : null,
                icon: const Icon(Icons.remove_rounded),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: TextField(
                  controller: _amount,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,/ ¼½¾⅓⅔]'))],
                  textAlign: TextAlign.center,
                  decoration: InputDecoration(
                    labelText: 'Amount',
                    hintText: 'Not set',
                    errorText: error,
                    errorMaxLines: 3,
                    suffixText: q == null ? null : unitLabel(_unit, q),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: Space.sm),
              IconButton.outlined(
                tooltip: 'More',
                onPressed: () => _step(1),
                icon: const Icon(Icons.add_rounded),
              ),
            ]),
            const SizedBox(height: Space.lg),
            Text('Unit', style: theme.textTheme.titleSmall),
            const SizedBox(height: Space.sm),
            Wrap(spacing: Space.sm, runSpacing: Space.sm, children: [
              for (final u in measureUnits)
                ChoiceChip(
                  label: Text(unitLabel(u, q)),
                  selected: _unit == u,
                  onSelected: (_) => setState(() => _unit = u),
                ),
            ]),
            const SizedBox(height: Space.lg),
            const Divider(height: 1),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_outlined),
              title: const Text('Best before'),
              subtitle: Text(_expires == null ? 'Not set' : DateFormat.yMMMd().format(_expires!)),
              trailing: _expires == null
                  ? null
                  : TextButton(onPressed: () => setState(() => _expires = null), child: const Text('Clear')),
              onTap: _pickDate,
            ),
            const Divider(height: 1),
            if (_error != null) ...[const SizedBox(height: Space.md), InlineBanner(text: _error!, isError: true)],
            const SizedBox(height: Space.lg),
            FilledButton(
              onPressed: _saving || error != null || !_changed ? null : _save,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              child: _saving
                  ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Save'),
            ),
          ]),
        ),
      ),
    );
  }
}
