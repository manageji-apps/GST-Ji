import 'package:flutter/material.dart';

import 'app_state.dart';
import 'db.dart';
import 'perms.dart';
import 'store.dart';
import 'util.dart';
import '../widgets.dart';

// ====================================================================== record types
const tUnit = 'unit'; // branch / department: the scope a person is assigned to
const tParty = 'party';
const tItem = 'item';
const tInvoice = 'invoice';
const tPurchase = 'purchase';
const tNote = 'note';
const tRet = 'ret';
const tAudit = 'audit';
const tSettings = 'settings';
const entityTypes = {tUnit, tParty, tItem, tInvoice, tPurchase, tNote, tRet, tAudit, tSettings};
/// Types where the newest write simply wins (no conflict dialog).
const lastWriterWinsTypes = {tAudit, tSettings};
/// Types that must reach a new device before the records that refer to them.
const syncFirstTypes = {tUnit, tParty, tItem, tPurchase, tRet};

// ====================================================================== field model
enum FT { text, multiline, number, money, date, time, choice, ref, multiref, flag, phone, email }

class Fld {
  final String key, label;
  final FT t;
  final List<String> opts;
  final String? ref; // record type this field points to
  final bool req;
  final String? hint;
  final String? def;
  const Fld(this.key, this.label, this.t, {this.opts = const [], this.ref, this.req = false, this.hint, this.def});
}

/// A one-tap workflow button on a record (Approve, Resolve, Check out ...): sets fields and saves.
class RecAction {
  final String label;
  final IconData icon;
  final Set<String>? roles; // null = anyone who may edit the record
  final bool Function(Rec) visible;
  final Map<String, dynamic> Function(Rec) apply;
  final String? confirm;
  const RecAction(this.label, this.icon, this.visible, this.apply, {this.roles, this.confirm});
}

/// Records of another type that point to this one (replies of a ticket, movements of an item ...), shown on the detail screen.
class ChildDef {
  final String type, refKey, label;
  const ChildDef(this.type, this.refKey, this.label);
}

typedef SpecBefore = Future<Map<String, dynamic>?> Function(Map<String, dynamic> data, Rec? existing);
typedef SpecAfter = Future<void> Function(Rec rec);

/// 0 = none, 1 = fine (green), 2 = soon (orange), 3 = overdue / expired (light red).
Color? alertTint(int level) => switch (level) { 3 => const Color(0xFFFFDADA), 2 => const Color(0xFFFFE8CC), 1 => const Color(0xFFDDF3E1), _ => null };
Color alertColor(int level) => switch (level) { 3 => const Color(0xFFE5484D), 2 => const Color(0xFFF08A24), _ => const Color(0xFF2EA66B) };

class Spec {
  final String type, title, plural;
  final IconData icon;
  final Color color;
  final List<Fld> fields;
  final String Function(Rec) titleOf;
  final String Function(Rec) subtitleOf;
  final String? statusKey; // field shown as a coloured chip
  final String? numberPrefix; // e.g. 'TKT' -> TKT-2026-001 in field `no`
  final String? dateKey; // used to sort
  final bool descending;
  final int Function(Rec)? alert; // colour coding of a row (see alertTint)
  final List<RecAction> actions;
  final List<ChildDef> children;
  final SpecBefore? beforeSave;
  final SpecAfter? afterSave;
  final int? alertRecent; // the Alerts screen only lists records of the last N days (history types)
  final String? privType; // (not used by the generated apps)
  final List<Fld> privFields;
  const Spec({
    required this.type, required this.title, required this.plural, required this.icon, required this.color, required this.fields,
    required this.titleOf, required this.subtitleOf, this.statusKey, this.numberPrefix, this.dateKey, this.descending = false,
    this.alert, this.actions = const [], this.children = const [], this.beforeSave, this.afterSave, this.alertRecent, this.privType, this.privFields = const [],
  });

  Fld? field(String k) {
    for (final f in [...fields, ...privFields]) {
      if (f.key == k) return f;
    }
    return null;
  }
}

String _s(Rec r, String k) => r.s(k);

/// 1234567.5 -> "12,34,567.50" (Indian digit grouping).
String money(num v) {
  final neg = v < 0;
  final parts = v.abs().toStringAsFixed(2).split('.');
  var i = parts[0];
  if (i.length > 3) {
    final last3 = i.substring(i.length - 3);
    var rest = i.substring(0, i.length - 3);
    final g = <String>[];
    while (rest.length > 2) {
      g.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) g.insert(0, rest);
    i = '${g.join(',')},$last3';
  }
  return '${neg ? '-' : ''}$i.${parts[1]}';
}

/// Colour of a status chip.
Color statusColor(String s) {
  const green = {'Active', 'Approved', 'Completed', 'Resolved', 'Closed', 'Done', 'Present', 'Received', 'Valid', 'Delivered', 'Paid', 'Available', 'Verified', 'Passed', 'Fixed'};
  const orange = {'Pending', 'Planned', 'Requested', 'Submitted', 'New', 'Open', 'In progress', 'In Progress', 'On hold', 'On Hold', 'Assigned', 'Waiting', 'Late', 'Half day', 'Draft', 'Scheduled', 'Due soon', 'Low stock'};
  const red = {'Rejected', 'Cancelled', 'Inactive', 'Absent', 'Overdue', 'Expired', 'Breached', 'Urgent', 'Failed', 'Out of stock', 'Suspended'};
  if (green.contains(s)) return const Color(0xFF2E9E5B);
  if (orange.contains(s)) return const Color(0xFFE08A00);
  if (red.contains(s)) return const Color(0xFFD64545);
  return const Color(0xFF3F7FEA);
}

double num_(Rec r, String k) => double.tryParse(r.s(k)) ?? 0;
String _joinNonEmpty(Iterable<String> a, [String sep = ' · ']) => a.where((x) => x.trim().isNotEmpty).join(sep);
int daysTo(String? date) {
  final d = parseDate(date);
  return d == null ? 99999 : d.difference(today()).inDays;
}
/// Light red when the date has passed, orange when it is within [soon] days, green otherwise (0 when there is no date).
int dateAlert(String? date, [int soon = 10]) {
  if (date == null || date.isEmpty) return 0;
  final n = daysTo(date);
  return n < 0 ? 3 : (n <= soon ? 2 : 1);
}

// ====================================================================== choices
const itemGstpct = ['0', '5', '12', '18', '28'];
const invoiceSupply = ['Intra-state', 'Inter-state'];
const invoiceReversecharge = ['No', 'Yes'];
const invoiceStatus = ['Draft', 'Issued', 'Cancelled'];
const purchaseItc = ['Not claimed', 'Claimed', 'Ineligible'];
const noteKind = ['Credit note', 'Debit note'];
const retKind = ['GSTR-1', 'GSTR-3B', 'GSTR-9'];
const retStatus = ['Pending', 'Filed'];

final specUnit = Spec(
  type: tUnit, title: 'Branch', plural: 'Branches', icon: Icons.apartment_rounded, color: const Color(0xFF8B6CF0),
  fields: const [
    Fld('name', 'Name', FT.text, req: true),
    Fld('code', 'Code', FT.text),
    Fld('address', 'Address / location', FT.multiline),
    Fld('head', 'Head / in-charge', FT.text),
  ],
  titleOf: (r) => _s(r, 'name'), subtitleOf: (r) => _joinNonEmpty([_s(r, 'code'), _s(r, 'head')]),
);

final specParty = Spec(
  type: tParty, title: 'Party', plural: 'Parties', icon: Icons.people_alt_rounded, color: const Color(0xFF2F6AE0),
  fields: [
    Fld('name', 'Name', FT.text, req: true),
    Fld('gstin', 'GSTIN', FT.text),
    Fld('state', 'State', FT.text),
    Fld('mobile', 'Mobile', FT.phone),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('name')]),
  subtitleOf: (r) => _joinNonEmpty([r.s('gstin'), r.s('state'), r.s('mobile')]),
  beforeSave: partyBefore,
);

final specItem = Spec(
  type: tItem, title: 'Item', plural: 'Items', icon: Icons.receipt_long_rounded, color: const Color(0xFF2EA66B),
  fields: [
    Fld('name', 'Name', FT.text, req: true),
    Fld('hsn', 'HSN / SAC', FT.text),
    Fld('gstPct', 'GST %', FT.choice, opts: itemGstpct, def: '18'),
    Fld('unit', 'Unit', FT.text),
    Fld('price', 'Price', FT.money),
    Fld('cess', 'Cess', FT.number),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('name')]),
  subtitleOf: (r) => _joinNonEmpty([r.s('hsn'), r.s('gstPct'), r.s('unit')]),
  beforeSave: itemBefore,
);

final specInvoice = Spec(
  type: tInvoice, title: 'GST invoice', plural: 'GST invoices', icon: Icons.inventory_2_rounded, color: const Color(0xFFF08A24),
  fields: [
    Fld('partyId', 'Party', FT.ref, ref: tParty, req: true),
    Fld('invoiceDate', 'Invoice date', FT.date, req: true),
    Fld('placeOfSupply', 'Place of supply', FT.text),
    Fld('supply', 'Supply', FT.choice, opts: invoiceSupply, def: 'Intra-state'),
    Fld('taxable', 'Taxable', FT.money, req: true),
    Fld('gstPct', 'GST %', FT.number, def: '18'),
    Fld('cgst', 'Cgst', FT.money),
    Fld('sgst', 'Sgst', FT.money),
    Fld('igst', 'Igst', FT.money),
    Fld('total', 'Total', FT.money),
    Fld('reverseCharge', 'Reverse charge', FT.choice, opts: invoiceReversecharge, def: 'No'),
    Fld('eInvoiceRef', 'E invoice ref', FT.text),
    Fld('status', 'Status', FT.choice, opts: invoiceStatus, def: 'Issued'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('no'), r.s('partyName')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('invoiceDate')), (r.s('taxable').isEmpty ? '' : money(num_(r, 'taxable'))), (r.s('total').isEmpty ? '' : money(num_(r, 'total')))]),
  statusKey: 'status',
  numberPrefix: 'INV',
  dateKey: 'invoiceDate',
  descending: true,
  beforeSave: invoiceBefore,
);

final specPurchase = Spec(
  type: tPurchase, title: 'Purchase (input credit)', plural: 'Purchases and ITC', icon: Icons.event_note_rounded, color: const Color(0xFF8B6CF0),
  fields: [
    Fld('supplier', 'Supplier', FT.text, req: true),
    Fld('supplierGstin', 'Supplier GSTIN', FT.text),
    Fld('invoiceNo', 'Invoice no', FT.text),
    Fld('purDate', 'Pur date', FT.date, req: true),
    Fld('taxable', 'Taxable', FT.money),
    Fld('taxAmount', 'Tax', FT.money),
    Fld('itc', 'ITC claimed', FT.choice, opts: purchaseItc, def: 'Not claimed'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('supplier'), r.s('invoiceNo')]),
  subtitleOf: (r) => _joinNonEmpty([r.s('supplierGstin'), fmtDate(r.s('purDate')), (r.s('taxable').isEmpty ? '' : money(num_(r, 'taxable')))]),
  dateKey: 'purDate',
  descending: true,
);

final specNote = Spec(
  type: tNote, title: 'Credit / debit note', plural: 'Credit and debit notes', icon: Icons.assignment_rounded, color: const Color(0xFFE5484D),
  fields: [
    Fld('invoiceId', 'GST invoice', FT.ref, ref: tInvoice, req: true),
    Fld('noteDate', 'Note date', FT.date, req: true),
    Fld('kind', 'Kind', FT.choice, opts: noteKind, def: 'Credit note'),
    Fld('reason', 'Reason', FT.text),
    Fld('taxable', 'Taxable', FT.money),
    Fld('tax', 'Tax', FT.money),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('no'), r.s('invoiceName'), r.s('kind')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('noteDate')), r.s('reason'), (r.s('taxable').isEmpty ? '' : money(num_(r, 'taxable')))]),
  numberPrefix: 'CDN',
  dateKey: 'noteDate',
  descending: true,
);

final specRet = Spec(
  type: tRet, title: 'Return', plural: 'Returns data', icon: Icons.payments_rounded, color: const Color(0xFF0EA5C6),
  fields: [
    Fld('kind', 'Kind', FT.choice, opts: retKind, def: 'GSTR-1'),
    Fld('period', 'Period', FT.text, req: true),
    Fld('dueDate', 'Due date', FT.date, req: true),
    Fld('status', 'Status', FT.choice, opts: retStatus, def: 'Pending'),
    Fld('filedOn', 'Filed on', FT.date),
    Fld('remarks', 'Remarks', FT.text),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('kind'), r.s('period')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('dueDate')), r.s('status')]),
  statusKey: 'status',
  dateKey: 'dueDate',
  descending: true,
  alert: (r) => retAlert(r),
  actions: [
      RecAction('Mark filed', Icons.task_alt, (r) => r.s('status') == 'Pending', (r) => {'status': 'Filed', 'filedOn': dateStr(today())}, roles: {'org_admin', 'owner', 'accountant'}, ),
    ],
);

final Map<String, Spec> specs = {
  tUnit: specUnit,
  tParty: specParty,
  tItem: specItem,
  tInvoice: specInvoice,
  tPurchase: specPurchase,
  tNote: specNote,
  tRet: specRet,
};

/// Choices a person may pick (approvals can only be given by the right roles; the spreadsheet script refuses them from anyone else).
List<String> domainOptions(Spec spec, Fld f, Map<String, dynamic> v) {
  return f.opts;
}

/// Called when a field changes in a form (dependent choices).
void domainOnChange(Spec spec, String key, Map<String, dynamic> v) {
}

void _say(String m) {
  final c = navKey.currentContext;
  if (c != null) toast(c, m);
}

double _r2(double v) => double.parse(v.toStringAsFixed(2));

double _nv(dynamic v) => double.tryParse('${v ?? ''}') ?? 0;


Future<Map<String, dynamic>?> partyBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if (existing == null && '${d['name'] ?? ''}'.isNotEmpty) {
    if ((await Store.list(tParty)).any((x) => x.s('name').toLowerCase() == '${d['name'] ?? ''}'.toLowerCase())) {
      _say('This name already exists.');
      return null;
    }
  }
  if ('${d['gstin'] ?? ''}'.isNotEmpty && '${d['gstin']}'.length != 15) {
    _say('A GSTIN has 15 characters.');
    return null;
  }
  return d;
}

Future<Map<String, dynamic>?> itemBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  if (existing == null && '${d['name'] ?? ''}'.isNotEmpty) {
    if ((await Store.list(tItem)).any((x) => x.s('name').toLowerCase() == '${d['name'] ?? ''}'.toLowerCase())) {
      _say('This name already exists.');
      return null;
    }
  }
  return d;
}

Future<Map<String, dynamic>?> invoiceBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  d['cgst'] = '${d['supply']}' == 'Inter-state' ? 0 : _r2(_nv(d['taxable']) * _nv(d['gstPct']) / 200);
  d['sgst'] = '${d['supply']}' == 'Inter-state' ? 0 : _r2(_nv(d['taxable']) * _nv(d['gstPct']) / 200);
  d['igst'] = '${d['supply']}' == 'Inter-state' ? _r2(_nv(d['taxable']) * _nv(d['gstPct']) / 100) : 0;
  d['total'] = _r2(_nv(d['taxable']) + _nv(d['cgst']) + _nv(d['sgst']) + _nv(d['igst']));
  return d;
}

int retAlert(Rec r) {
  if ({'Filed'}.contains(r.s('status'))) return 1;
  return dateAlert(r.s('dueDate'), 7);
}