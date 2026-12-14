/// How a discount is given: a percentage or a fixed QAR amount.
enum DiscountType {
  percent,
  amount;

  static DiscountType parse(Object? v) =>
      v == 'amount' ? DiscountType.amount : DiscountType.percent;
}

/// Rounds to whole dirhams (two decimals), as money is shown and stored.
double roundQar(num v) => (v * 100).round() / 100;

/// A discount on one order line or on the whole order.
class Discount {
  final DiscountType type;

  /// Percent (0–100) or QAR, by [type].
  final double value;

  const Discount(this.type, this.value, {bool perUnit = false})
    : perUnit = perUnit && type == DiscountType.amount;

  /// For an amount on an order line: [value] comes off each unit, so QAR 4
  /// on 2 × QAR 9 takes off QAR 8.
  final bool perUnit;

  bool get isPercent => type == DiscountType.percent;

  /// What it takes off [base] ([units] items), rounded to two decimals and
  /// never more than [base] itself, so a total cannot go below zero.
  double amountOn(double base, {int units = 1}) {
    if (base <= 0 || value <= 0) return 0;
    final raw = isPercent
        ? base * value / 100
        : perUnit
        ? value * units
        : value;
    final r = roundQar(raw);
    return r > base ? roundQar(base) : r;
  }

  /// e.g. "10%" or "QAR 5.00"; used next to the amount it takes off.
  String get label {
    if (isPercent) {
      final v = value == value.roundToDouble()
          ? value.toStringAsFixed(0)
          : value.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');
      return '$v%';
    }
    return 'QAR ${value.toStringAsFixed(2)}${perUnit ? ' each' : ''}';
  }

  /// Stored with the amount it took off, so the store shows it as is.
  Map<String, Object?> toMap(double base, {int units = 1}) => {
    'type': type.name,
    'value': value,
    if (perUnit) 'perUnit': true,
    'amount': amountOn(base, units: units),
  };

  static Discount? fromMap(Object? m) {
    if (m is! Map) return null;
    final v = (m['value'] as num?)?.toDouble() ?? 0;
    if (v <= 0) return null;
    return Discount(
      DiscountType.parse(m['type']),
      v,
      perUnit: m['perUnit'] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Discount &&
      other.type == type &&
      other.value == value &&
      other.perUnit == perUnit;

  @override
  int get hashCode => Object.hash(type, value, perUnit);
}
