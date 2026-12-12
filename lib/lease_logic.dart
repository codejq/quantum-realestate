/// Lease arithmetic with no Flutter or database: the payment schedule, how a
/// receipt is spread over installments, and how much of a payment is taxable.
library;

double _r2(num v) => (v * 100).roundToDouble() / 100;

String _2(int v) => v.toString().padLeft(2, '0');

/// Dates are stored as yyyy-MM-dd text.
String dbDate(DateTime d) => '${d.year}-${_2(d.month)}-${_2(d.day)}';
DateTime? parseDbDate(Object? s) => s == null || '$s'.isEmpty ? null : DateTime.tryParse('$s');

DateTime today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

/// [d] moved by [months], kept on the same day of the month where it exists
/// (31 Jan + 1 month = 28/29 Feb).
DateTime addMonths(DateTime d, int months) {
  final y = d.year + ((d.month - 1 + months) ~/ 12);
  final m = (d.month - 1 + months) % 12 + 1;
  final last = DateTime(y, m + 1, 0).day;
  return DateTime(y, m, d.day > last ? last : d.day);
}

/// The last day of a lease of [months] starting on [start].
DateTime leaseEnd(DateTime start, int months) => addMonths(start, months).subtract(const Duration(days: 1));

/// Which parts of a lease carry VAT.
enum VatMode { none, rent, commission, both }

VatMode vatModeOf(Object? s) => VatMode.values.firstWhere((m) => m.name == s, orElse: () => VatMode.none);

class LeaseTerms {
  final DateTime start;
  final int months;
  final int every; // pay every N months
  final double annualRent;
  final double increasePct; // added to the rent each new contract year
  final double commissionAnnual; // office commission, charged once per contract year
  final double commissionFixed; // one-off, with the first installment
  final double water; // with the first installment
  final double services; // with the first installment
  final double deposit; // refundable insurance, with the first installment
  final VatMode vatMode;
  final double vatRate;

  const LeaseTerms({
    required this.start,
    required this.months,
    required this.every,
    required this.annualRent,
    this.increasePct = 0,
    this.commissionAnnual = 0,
    this.commissionFixed = 0,
    this.water = 0,
    this.services = 0,
    this.deposit = 0,
    this.vatMode = VatMode.none,
    this.vatRate = 0,
  });

  bool get vatOnRent => vatMode == VatMode.rent || vatMode == VatMode.both;
  bool get vatOnCommission => vatMode == VatMode.commission || vatMode == VatMode.both;

  /// The yearly rent in contract year [year] (0 = first year).
  double rentInYear(int year) {
    var r = annualRent;
    for (var k = 0; k < year; k++) {
      r = r * (1 + increasePct / 100);
    }
    return r;
  }
}

class Installment {
  int? id;
  final int seq;
  final DateTime due;
  final double rent, commission, water, services, deposit, vat;
  double paid;

  Installment({
    this.id,
    required this.seq,
    required this.due,
    this.rent = 0,
    this.commission = 0,
    this.water = 0,
    this.services = 0,
    this.deposit = 0,
    this.vat = 0,
    this.paid = 0,
  });

  double get amount => _r2(rent + commission + water + services + deposit + vat);
  double get left => _r2(amount - paid);
  bool get settled => left <= 0.004;

  Map<String, Object?> toRow() => {
        'seq': seq,
        'due': dbDate(due),
        'rent': rent,
        'commission': commission,
        'water': water,
        'services': services,
        'deposit': deposit,
        'vat': vat,
        'amount': amount,
        'paid': paid,
      };

  factory Installment.fromRow(Map<String, Object?> r) => Installment(
        id: r['id'] as int?,
        seq: r['seq'] as int,
        due: parseDbDate(r['due'])!,
        rent: (r['rent'] as num).toDouble(),
        commission: (r['commission'] as num).toDouble(),
        water: (r['water'] as num).toDouble(),
        services: (r['services'] as num).toDouble(),
        deposit: (r['deposit'] as num).toDouble(),
        vat: (r['vat'] as num).toDouble(),
        paid: (r['paid'] as num).toDouble(),
      );
}

/// The payment schedule: one installment every [LeaseTerms.every] months,
/// rent rising by the yearly increase, the yearly commission on the first
/// installment of each contract year, and the one-off amounts on the first.
List<Installment> buildSchedule(LeaseTerms t) {
  final every = t.every.clamp(1, 120);
  final out = <Installment>[];
  var rentSoFar = 0.0;
  var exactSoFar = 0.0;
  for (var start = 0, seq = 1; start < t.months; start += every, seq++) {
    final end = (start + every).clamp(0, t.months);
    var exact = 0.0;
    var commission = 0.0;
    for (var m = start; m < end; m++) {
      exact += t.rentInYear(m ~/ 12) / 12;
      if (m % 12 == 0) commission += t.commissionAnnual;
    }
    // Round each installment but keep the running total exact, so the
    // installments add up to the contract's rent to the halala.
    exactSoFar += exact;
    final rent = _r2(_r2(exactSoFar) - rentSoFar);
    rentSoFar = _r2(rentSoFar + rent);
    final first = seq == 1;
    if (first) commission += t.commissionFixed;
    final services = first ? t.services : 0.0;
    final vatBase = (t.vatOnRent ? rent + services : 0) + (t.vatOnCommission ? commission : 0);
    out.add(Installment(
      seq: seq,
      due: addMonths(t.start, start),
      rent: rent,
      commission: _r2(commission),
      water: first ? t.water : 0,
      services: services,
      deposit: first ? t.deposit : 0,
      vat: _r2(vatBase * t.vatRate / 100),
    ));
  }
  return out;
}

/// Spreads [amount] over the unpaid installments, oldest first.
/// Returns installment id → amount; anything left over is not allocated.
Map<int, double> allocate(List<Installment> plan, double amount) {
  final out = <int, double>{};
  var left = _r2(amount);
  for (final i in [...plan]..sort((a, b) => a.due.compareTo(b.due))) {
    if (left <= 0) break;
    if (i.settled || i.id == null) continue;
    final take = i.left < left ? i.left : left;
    out[i.id!] = _r2(take);
    left = _r2(left - take);
  }
  return out;
}

/// The taxable part of a payment towards [i]: (net before VAT, VAT), in the
/// proportion the installment carries them.
(double, double) taxablePart(Installment i, double paid, {required bool vatOnRent, required bool vatOnCommission}) {
  if (i.vat <= 0 || i.amount <= 0) return (0, 0);
  final base = (vatOnRent ? i.rent + i.services : 0) + (vatOnCommission ? i.commission : 0);
  final share = paid / i.amount;
  return (_r2(base * share), _r2(i.vat * share));
}

/// How an unpaid installment stands on [day]: overdue, due within 30 days, or later.
enum DueState { overdue, soon, later, paid }

DueState dueState(Installment i, DateTime day) {
  if (i.settled) return DueState.paid;
  if (i.due.isBefore(day)) return DueState.overdue;
  if (i.due.isBefore(day.add(const Duration(days: 31)))) return DueState.soon;
  return DueState.later;
}
