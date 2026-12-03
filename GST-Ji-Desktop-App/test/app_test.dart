import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gst_ji/core/app_state.dart';
import 'package:gst_ji/core/db.dart';
import 'package:gst_ji/core/report_data.dart';
import 'package:gst_ji/core/store.dart';
import 'package:gst_ji/core/util.dart';
import 'package:gst_ji/screens/dashboard.dart';
import 'package:gst_ji/screens/forms.dart';
import 'package:gst_ji/screens/notifications_screen.dart';
import 'package:gst_ji/screens/reports_screen.dart';
import 'package:gst_ji/ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final ids = <String, String>{};
final samples = <String, Map<String, dynamic>>{
    tParty: {"name": "Sample name", "gstin": "29ABCDE1234F1Z5", "state": "Sample state", "mobile": "9000000001"},
    tItem: {"name": "Sample name", "hsn": "Sample hsn / sac", "gstPct": "18", "unit": "Sample unit", "price": "100", "cess": "2"},
    tInvoice: {"invoiceDate": "2026-11-25", "placeOfSupply": "Sample place of supply", "supply": "Intra-state", "taxable": "100", "gstPct": "18", "cgst": "100", "sgst": "100", "igst": "100", "total": "100", "reverseCharge": "No", "eInvoiceRef": "Sample e invoice ref", "status": "Issued"},
    tPurchase: {"supplier": "Sample supplier", "supplierGstin": "29ABCDE1234F1Z5", "invoiceNo": "Sample invoice no", "purDate": "2026-11-25", "taxable": "100", "taxAmount": "100", "itc": "Not claimed"},
    tNote: {"noteDate": "2026-11-25", "kind": "Credit note", "reason": "Sample reason", "taxable": "100", "tax": "100"},
    tRet: {"kind": "GSTR-1", "period": "Sample period", "dueDate": "2026-12-05", "status": "Pending", "filedOn": "2026-11-25", "remarks": "Sample remarks"},
};

Future<void> show(WidgetTester t, Widget w, {Size size = const Size(420, 900)}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  await t.runAsync(() async {
    await t.pumpWidget(MaterialApp(theme: buildTheme(Brightness.light), builder: (c, child) => SkyBackground(child: child!), home: KeyedSubtree(key: UniqueKey(), child: w)));
    for (var i = 0; i < 3; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await t.pump(const Duration(milliseconds: 100));
    }
  });
  await t.pump(const Duration(milliseconds: 300));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('ji_test');
    await databaseFactory.setDatabasesPath(dir.path);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (call) async => dir.path);
    final a = AppState.instance;
    a.session = {'mobile': '9000000001', 'name': 'Admin One', 'role': 'admin', 'status': 'approved', 'orgId': 'org1', 'local': true};
    a.org = {'id': 'org1', 'name': 'Grace Org', 'code': 'ABCDEFGH'};
    final u = await Store.save(tUnit, data: {'name': 'Main branch'});
    ids[tUnit] = u.id;
    for (final e in samples.entries) {
      final d = {...e.value};
      if (specs[e.key]!.field('unitId') != null) d['unitId'] = u.id;
      ids[e.key] = (await Store.save(e.key, data: d)).id;
    }
  });

  testWidgets('dashboard on a phone and on a wide window', (t) async {
    await show(t, Scaffold(body: DashboardBody(open: (_) {})));
    expect(find.text('At a Glance'), findsOneWidget);
    await show(t, Scaffold(body: DashboardBody(open: (_) {}, showTools: false)), size: const Size(1280, 800));
    expect(find.text('At a Glance'), findsOneWidget);
  });

  testWidgets('every list, detail and form renders', (t) async {
    for (final spec in specs.values) {
      await show(t, EntityListScreen(spec: spec));
      expect(find.byType(RecordRow), findsWidgets, reason: spec.plural);
      await show(t, EntityDetailScreen(id: ids[spec.type]!, spec: spec));
      expect(find.text(spec.title), findsWidgets, reason: spec.title);
      await show(t, EntityEditScreen(spec: spec, id: ids[spec.type]));
      expect(find.byType(TextFormField), findsWidgets, reason: spec.title);
    }
  });

  testWidgets('alerts and reports', (t) async {
    await show(t, const NotificationsScreen());
    await show(t, const ReportsScreen());
    for (final n in reportNames) {
      final r = await t.runAsync(() => buildReport(n, DateRange(DateTime(2000), DateTime(2100))));
      expect(r!.headers, isNotEmpty, reason: n);
    }
  });
  test('party: before-save rules accept the saved sample record', () async {
    final rec = await Store.get(ids[tParty]!);
    final d = await partyBefore({...rec!.data}, rec);
    expect(d, isNotNull);
  });
  test('item: before-save rules accept the saved sample record', () async {
    final rec = await Store.get(ids[tItem]!);
    final d = await itemBefore({...rec!.data}, rec);
    expect(d, isNotNull);
  });
  test('invoice: before-save rules accept the saved sample record', () async {
    final rec = await Store.get(ids[tInvoice]!);
    final d = await invoiceBefore({...rec!.data}, rec);
    expect(d, isNotNull);
  });
}
