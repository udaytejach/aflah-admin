import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;

/// How a settlement was paid.
enum SettlementMode {
  cash('Cash'),
  bankTransfer('Bank Transfer');

  const SettlementMode(this.label);
  final String label;

  static SettlementMode parse(Object? v) =>
      v == 'bankTransfer' ? bankTransfer : cash;
}

/// A payment received against a credit order; several make up a partial
/// settlement.
class Settlement {
  const Settlement({
    required this.id,
    required this.amount,
    required this.mode,
    required this.at,
    this.reference = '',
    this.recordedBy = '',
    this.batchId = '',
    this.batchTotal = 0,
    this.atDelivery = false,
  });

  /// Paid when the order was handed over, with the rest left on credit.
  final bool atDelivery;

  final String id;

  /// QAR received.
  final double amount;
  final SettlementMode mode;

  /// When the money was received.
  final DateTime at;

  /// e.g. a bank transfer reference or receipt number.
  final String reference;

  /// The admin who recorded it.
  final String recordedBy;

  /// For one part of a lump sum spread over several orders: the id shared
  /// by every part, and the whole amount received. Empty and 0 otherwise.
  final String batchId;
  final double batchTotal;

  bool get isLumpSumPart => batchId.isNotEmpty;

  factory Settlement.fromMap(Map<String, dynamic> m) => Settlement(
    id: '${m['id'] ?? ''}',
    amount: ((m['amount'] as num?) ?? 0).toDouble(),
    mode: SettlementMode.parse(m['mode']),
    at: (m['at'] as Timestamp?)?.toDate() ?? DateTime.now(),
    reference: '${m['reference'] ?? ''}',
    recordedBy: '${m['recordedBy'] ?? ''}',
    batchId: '${m['batchId'] ?? ''}',
    batchTotal: ((m['batchTotal'] as num?) ?? 0).toDouble(),
    atDelivery: m['atDelivery'] == true,
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'amount': amount,
    'mode': mode.name,
    'at': Timestamp.fromDate(at),
    'reference': reference,
    'recordedBy': recordedBy,
    if (batchId.isNotEmpty) 'batchId': batchId,
    if (batchId.isNotEmpty) 'batchTotal': batchTotal,
    if (atDelivery) 'atDelivery': true,
  };
}

/// How a payment reads on an invoice, e.g. "Paid at delivery (Cash)" or
/// "Paid 20 Dec 2026 (Bank Transfer)". [date] formats the day.
String paymentLabel(Settlement s, String Function(DateTime) date) =>
    s.atDelivery
    ? 'Paid at delivery (${s.mode.label})'
    : 'Paid ${date(s.at)} (${s.mode.label})';

/// Credit terms: a number of days after delivery (the invoice date), or a
/// fixed date.
class CreditTerms {
  const CreditTerms.days(int this.days) : until = null;
  const CreditTerms.until(DateTime this.until) : days = null;

  final int? days;
  final DateTime? until;

  /// The common choices.
  static const presets = [CreditTerms.days(30), CreditTerms.days(45)];

  /// When payment is due: [until], or [days] after delivery. Null while a
  /// days-based order is not delivered yet.
  DateTime? dueFrom(DateTime? deliveredAt) {
    if (until != null) return until;
    if (deliveredAt == null) return null;
    final d = deliveredAt.add(Duration(days: days!));
    return DateTime(d.year, d.month, d.day);
  }

  /// e.g. "30 days" or "until 15 Jan 2027" (the caller formats the date).
  String describe(String Function(DateTime) date) =>
      until != null ? 'until ${date(until!)}' : '$days days';

  static CreditTerms? fromMap(Object? m) {
    if (m is! Map) return null;
    final until = m['dueDate'];
    if (until is Timestamp) return CreditTerms.until(until.toDate());
    final days = (m['days'] as num?)?.toInt();
    return days == null || days <= 0 ? null : CreditTerms.days(days);
  }

  Map<String, Object?> toMap() =>
      until != null ? {'dueDate': Timestamp.fromDate(until!)} : {'days': days};

  @override
  bool operator ==(Object other) =>
      other is CreditTerms && other.days == days && other.until == until;

  @override
  int get hashCode => Object.hash(days, until);
}

/// The store's pay-now methods, plus credit, which only the admin gives.
const creditMethod = 'Credit';
