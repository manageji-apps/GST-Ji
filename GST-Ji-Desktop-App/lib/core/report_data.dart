import 'db.dart';
import 'store.dart';
import 'util.dart';

class ReportTable {
  final String title;
  final List<String> headers;
  final List<List<String>> rows;
  final List<String> notes;
  ReportTable(this.title, this.headers, this.rows, {this.notes = const []});
}

class DateRange {
  final DateTime from, to; // inclusive
  const DateRange(this.from, this.to);
  bool has(String? s) {
    final d = parseDate(s);
    return d != null && !d.isBefore(from) && !d.isAfter(to);
  }

  String get label => '${fmtDate(dateStr(from))} to ${fmtDate(dateStr(to))}';
}

String _n(num v) => v % 1 == 0 ? '${v.toInt()}' : v.toStringAsFixed(1);
String d(Rec x, String k) => x.s(k).isEmpty ? '' : fmtDate(x.s(k));

/// The reports of the requirements document. Every figure is calculated from the recorded data, not typed in.
const reportNames = ['Parties', 'Items', 'GST invoices', 'GST invoices by status', 'GST invoices by party', 'Purchases and ITC', 'Purchases and ITC by itc', 'Credit and debit notes', 'Returns data', 'Returns data by status', 'Overdue returns data', 'GST summary by party', 'Tax by supply type'];

Future<ReportTable> buildReport(String name, DateRange r) async {
  switch (name) {
    case 'Parties':
      final rows = [for (final x in await Store.sorted(tParty)) if (true) [x.s('name'), x.s('gstin'), x.s('state'), x.s('mobile')]];
      return ReportTable(name, ['Name', 'GSTIN', 'State', 'Mobile'], rows, notes: []);
    case 'Items':
      final rows = [for (final x in await Store.sorted(tItem)) if (true) [x.s('name'), x.s('hsn'), x.s('gstPct'), x.s('unit'), x.s('price'), x.s('cess')]];
      return ReportTable(name, ['Name', 'HSN / SAC', 'GST %', 'Unit', 'Price', 'Cess'], rows, notes: []);
    case 'GST invoices':
      final rows = [for (final x in await Store.sorted(tInvoice)) if (r.has(x.s('invoiceDate'))) [x.s('no'), x.s('partyName'), d(x, 'invoiceDate'), x.s('placeOfSupply'), x.s('supply'), x.s('taxable'), x.s('gstPct')]];
      return ReportTable(name, ['No', 'Party', 'Invoice date', 'Place of supply', 'Supply', 'Taxable', 'GST %'], rows, notes: []);
    case 'GST invoices by status':
      final rs = [for (final x in await Store.list(tInvoice)) if (r.has(x.s('invoiceDate'))) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'GST invoices by party':
      final rs = [for (final x in await Store.list(tInvoice)) if (r.has(x.s('invoiceDate'))) x];
      final by = <String, List<Rec>>{};
      for (final x in rs) {
        by.putIfAbsent(x.s('partyName').isEmpty ? '(none)' : x.s('partyName'), () => []).add(x);
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value.length}', _n(e.value.fold<double>(0, (a, x) => a + (double.tryParse(x.s('total')) ?? 0)))]];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Party', 'Count', 'Total'], rows, notes: [r.label]);
    case 'Purchases and ITC':
      final rows = [for (final x in await Store.sorted(tPurchase)) if (r.has(x.s('purDate'))) [x.s('supplier'), x.s('supplierGstin'), x.s('invoiceNo'), d(x, 'purDate'), x.s('taxable'), x.s('taxAmount')]];
      return ReportTable(name, ['Supplier', 'Supplier GSTIN', 'Invoice no', 'Pur date', 'Taxable', 'Tax'], rows, notes: []);
    case 'Purchases and ITC by itc':
      final rs = [for (final x in await Store.list(tPurchase)) if (r.has(x.s('purDate'))) x];
      final by = <String, List<Rec>>{};
      for (final x in rs) {
        by.putIfAbsent(x.s('itc').isEmpty ? '(none)' : x.s('itc'), () => []).add(x);
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value.length}', _n(e.value.fold<double>(0, (a, x) => a + (double.tryParse(x.s('taxAmount')) ?? 0)))]];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Itc', 'Count', 'Tax amount'], rows, notes: [r.label]);
    case 'Credit and debit notes':
      final rows = [for (final x in await Store.sorted(tNote)) if (r.has(x.s('noteDate'))) [x.s('no'), x.s('invoiceName'), d(x, 'noteDate'), x.s('kind'), x.s('reason'), x.s('taxable'), x.s('tax')]];
      return ReportTable(name, ['No', 'GST invoice', 'Note date', 'Kind', 'Reason', 'Taxable', 'Tax'], rows, notes: []);
    case 'Returns data':
      final rows = [for (final x in await Store.sorted(tRet)) if (r.has(x.s('dueDate'))) [x.s('kind'), x.s('period'), d(x, 'dueDate'), x.s('status'), d(x, 'filedOn'), x.s('remarks')]];
      return ReportTable(name, ['Kind', 'Period', 'Due date', 'Status', 'Filed on', 'Remarks'], rows, notes: []);
    case 'Returns data by status':
      final rs = [for (final x in await Store.list(tRet)) if (r.has(x.s('dueDate'))) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'Overdue returns data':
      final rows = [for (final x in await Store.sorted(tRet)) if (r.has(x.s('dueDate')) && (retAlert(x) == 3)) [x.s('kind'), x.s('period'), d(x, 'dueDate'), x.s('status'), d(x, 'filedOn'), x.s('remarks')]];
      return ReportTable(name, ['Kind', 'Period', 'Due date', 'Status', 'Filed on', 'Remarks'], rows, notes: ['Records whose date has passed and which are not finished.']);
    case 'GST summary by party':
      final rs = [for (final x in await Store.list(tInvoice)) if (r.has(x.s('invoiceDate'))) x];
      final by = <String, List<Rec>>{};
      for (final x in rs) {
        by.putIfAbsent(x.s('partyName').isEmpty ? '(none)' : x.s('partyName'), () => []).add(x);
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value.length}', _n(e.value.fold<double>(0, (a, x) => a + (double.tryParse(x.s('taxable')) ?? 0))), _n(e.value.fold<double>(0, (a, x) => a + (double.tryParse(x.s('cgst')) ?? 0))), _n(e.value.fold<double>(0, (a, x) => a + (double.tryParse(x.s('sgst')) ?? 0))), _n(e.value.fold<double>(0, (a, x) => a + (double.tryParse(x.s('igst')) ?? 0))), _n(e.value.fold<double>(0, (a, x) => a + (double.tryParse(x.s('total')) ?? 0)))]];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Party', 'Count', 'Taxable', 'Cgst', 'Sgst', 'Igst', 'Total'], rows, notes: [r.label]);
    case 'Tax by supply type':
      final rs = [for (final x in await Store.list(tInvoice)) if (r.has(x.s('invoiceDate'))) x];
      final by = <String, List<Rec>>{};
      for (final x in rs) {
        by.putIfAbsent(x.s('supply').isEmpty ? '(none)' : x.s('supply'), () => []).add(x);
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value.length}', _n(e.value.fold<double>(0, (a, x) => a + (double.tryParse(x.s('taxable')) ?? 0))), _n(e.value.fold<double>(0, (a, x) => a + (double.tryParse(x.s('cgst')) ?? 0))), _n(e.value.fold<double>(0, (a, x) => a + (double.tryParse(x.s('sgst')) ?? 0))), _n(e.value.fold<double>(0, (a, x) => a + (double.tryParse(x.s('igst')) ?? 0)))]];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Supply', 'Count', 'Taxable', 'Cgst', 'Sgst', 'Igst'], rows, notes: [r.label]);
  }
  return ReportTable(name, ['Report'], const [], notes: ['Unknown report']);
}
