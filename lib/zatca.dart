import 'dart:convert';

/// ZATCA (Saudi e-invoicing) Phase 1 QR code for a simplified tax invoice:
/// base64 of TLV fields 1 seller name, 2 VAT number, 3 time stamp,
/// 4 invoice total incl. VAT, 5 VAT total.
String zatcaQr({
  required String seller,
  required String vatNumber,
  required DateTime date,
  required double total,
  required double vat,
}) {
  final out = <int>[];
  void tlv(int tag, String value) {
    final bytes = utf8.encode(value);
    out
      ..add(tag)
      ..add(bytes.length)
      ..addAll(bytes);
  }

  tlv(1, seller);
  tlv(2, vatNumber);
  tlv(3, '${date.toUtc().toIso8601String().split('.').first}Z');
  tlv(4, total.toStringAsFixed(2));
  tlv(5, vat.toStringAsFixed(2));
  return base64.encode(out);
}
