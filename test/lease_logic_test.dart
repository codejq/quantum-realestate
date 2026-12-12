import 'package:flutter_test/flutter_test.dart';
import 'package:quantum_aqar/lease_logic.dart';

double sum(List<Installment> p, double Function(Installment) f) =>
    (p.fold(0.0, (a, i) => a + f(i)) * 100).roundToDouble() / 100;

void main() {
  test('addMonths keeps the day or clamps it to the month end', () {
    expect(addMonths(DateTime(2026, 1, 31), 1), DateTime(2026, 2, 28));
    expect(addMonths(DateTime(2026, 11, 15), 3), DateTime(2027, 2, 15));
    expect(leaseEnd(DateTime(2026, 1, 1), 12), DateTime(2026, 12, 31));
  });

  test('a one-year lease paid twice a year', () {
    final p = buildSchedule(LeaseTerms(
      start: DateTime(2026, 1, 1),
      months: 12,
      every: 6,
      annualRent: 30000,
      commissionAnnual: 750,
      water: 600,
      deposit: 1000,
    ));
    expect(p.length, 2);
    expect(p[0].due, DateTime(2026, 1, 1));
    expect(p[1].due, DateTime(2026, 7, 1));
    expect(p.map((i) => i.rent), [15000, 15000]);
    expect(p[0].commission, 750);
    expect(p[1].commission, 0);
    expect(p[0].water + p[0].deposit, 1600);
    expect(p.every((i) => i.vat == 0), isTrue);
  });

  test('rent that does not divide evenly still adds up to the halala', () {
    final p = buildSchedule(LeaseTerms(start: DateTime(2026, 3, 1), months: 12, every: 1, annualRent: 10000));
    expect(p.length, 12);
    expect(sum(p, (i) => i.rent), 10000);
  });

  test('two years with a yearly increase and commission each year', () {
    final p = buildSchedule(LeaseTerms(
      start: DateTime(2026, 1, 1),
      months: 24,
      every: 12,
      annualRent: 20000,
      increasePct: 5,
      commissionAnnual: 500,
    ));
    expect(p.map((i) => i.rent), [20000, 21000]);
    expect(p.map((i) => i.commission), [500, 500]);
  });

  test('commercial lease: VAT on rent and commission', () {
    final p = buildSchedule(LeaseTerms(
      start: DateTime(2026, 1, 1),
      months: 12,
      every: 12,
      annualRent: 100000,
      commissionAnnual: 2500,
      vatMode: VatMode.both,
      vatRate: 15,
    ));
    expect(p.single.vat, 15375);
    expect(p.single.amount, 117875);
    final (net, vat) = taxablePart(p.single, p.single.amount / 2, vatOnRent: true, vatOnCommission: true);
    expect(net, 51250);
    expect(vat, 7687.5);
  });

  test('payments go to the oldest installment first', () {
    final p = buildSchedule(LeaseTerms(start: DateTime(2026, 1, 1), months: 12, every: 3, annualRent: 12000));
    for (var i = 0; i < p.length; i++) {
      p[i].id = i + 1;
    }
    expect(allocate(p, 4500), {1: 3000, 2: 1500});
    p[0].paid = 3000;
    expect(allocate(p, 3000), {2: 3000});
  });

  test('due state: overdue, within 30 days, later and paid', () {
    final day = DateTime(2026, 6, 1);
    Installment at(DateTime d, {double paid = 0}) => Installment(seq: 1, due: d, rent: 100, paid: paid);
    expect(dueState(at(DateTime(2026, 5, 31)), day), DueState.overdue);
    expect(dueState(at(DateTime(2026, 6, 20)), day), DueState.soon);
    expect(dueState(at(DateTime(2026, 9, 1)), day), DueState.later);
    expect(dueState(at(DateTime(2026, 5, 1), paid: 100), day), DueState.paid);
  });
}
