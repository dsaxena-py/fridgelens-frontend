import 'package:flutter_test/flutter_test.dart';
import 'package:meallens/widgets/common.dart';

void main() {
  test('amounts read the way people say them', () {
    expect(formatAmount(1, 'piece'), '1 piece');
    expect(formatAmount(2, 'piece'), '2 pieces');
    expect(formatAmount(0.25, 'piece'), '¼ piece');
    expect(formatAmount(1.5, 'cup'), '1½ cups');
    expect(formatAmount(3, 'clove'), '3 cloves');
    expect(formatAmount(200, 'g'), '200 g');
    expect(formatAmount(2, 'tbsp'), '2 tbsp');
    expect(formatAmount(0.33, 'piece'), '⅓ piece');
    expect(formatAmount(1.2, 'ml'), '1.2 ml');
    expect(formatAmount(6, null), '6');
    expect(formatAmount(1.5, 'l'), '1½ L');
    expect(formatAmount(0.15, 'kg'), '0.15 kg');
  });

  test('dates read as days people recognise', () {
    final now = DateTime(2026, 12, 8, 9, 30);
    expect(dayText(DateTime(2026, 12, 8, 0, 5), now: now), 'Today');
    expect(dayText(DateTime(2026, 12, 7, 23, 59), now: now), 'Yesterday');
    expect(dayText(DateTime(2026, 11, 30, 18), now: now), 'Mon 30 Nov');
    expect(dayText(DateTime(2025, 12, 31), now: now), '31 Dec 2025');
    expect(whenText(DateTime(2026, 12, 8, 14, 5), now: now), 'Today, 14:05');
  });
}
