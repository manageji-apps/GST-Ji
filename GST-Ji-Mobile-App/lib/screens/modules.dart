import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/perms.dart';
import '../core/store.dart';
import '../core/util.dart';
import '../ui.dart';
import 'forms.dart';
import 'notifications_screen.dart';
import 'reports_screen.dart';
import 'users_screen.dart';
import 'backup_screen.dart';


/// One module of the app (a tile on the phone dashboard, an entry in the Windows sidebar).
class Module {
  final IconData icon;
  final String label;
  final Color color;
  final bool Function() visible;
  final Widget Function() build;
  final bool badge; // pending-approval badge
  const Module(this.icon, this.label, this.color, this.visible, this.build, {this.badge = false});
}

List<Module> allModules() => [
      Module(Icons.people_alt_rounded, 'Parties', const Color(0xFF2F6AE0), () => Perms.canRead(tParty), () => EntityListScreen(spec: specParty)),
      Module(Icons.receipt_long_rounded, 'Items', const Color(0xFF2EA66B), () => Perms.canRead(tItem), () => EntityListScreen(spec: specItem)),
      Module(Icons.inventory_2_rounded, 'GST invoices', const Color(0xFFF08A24), () => Perms.canRead(tInvoice), () => EntityListScreen(spec: specInvoice, prefill: {'invoiceDate': dateStr(today())})),
      Module(Icons.event_note_rounded, 'Purchases and ITC', const Color(0xFF8B6CF0), () => Perms.canRead(tPurchase), () => EntityListScreen(spec: specPurchase, prefill: {'purDate': dateStr(today())})),
      Module(Icons.assignment_rounded, 'Credit and debit notes', const Color(0xFFE5484D), () => Perms.canRead(tNote), () => EntityListScreen(spec: specNote, prefill: {'noteDate': dateStr(today())})),
      Module(Icons.payments_rounded, 'Returns data', const Color(0xFF0EA5C6), () => Perms.canRead(tRet), () => EntityListScreen(spec: specRet, prefill: {'dueDate': dateStr(today())})),

      Module(Icons.apartment_rounded, 'Branches', const Color(0xFF8B6CF0), () => Perms.canRead(tUnit), () => EntityListScreen(spec: specUnit)),
      Module(Icons.notifications_active_rounded, 'Alerts', accentViolet, () => true, () => const NotificationsScreen()),
      Module(Icons.insights_rounded, 'Reports', accentSky, () => Perms.reports, () => const ReportsScreen()),
      Module(Icons.manage_accounts_rounded, 'Users', accentViolet, () => AppState.instance.isAdmin, () => const UsersScreen()),
      Module(Icons.how_to_reg_rounded, 'Approvals', accentPink, () => AppState.instance.isAdmin, () => const UsersScreen(), badge: true),
      Module(Icons.backup_rounded, 'Backup', accentGreen, () => true, () => const BackupScreen()),
    ];

List<Module> visibleModules() => [for (final m in allModules()) if (m.visible()) m];

/// "+" shortcuts. Only what this person's roles may add.
List<(IconData, String, Color, Widget Function())> quickAddItems() => [
      if (Perms.canWrite(tParty)) (Icons.people_alt_rounded, 'Add party', const Color(0xFF2F6AE0), () => EntityEditScreen(spec: specParty)),
      if (Perms.canWrite(tItem)) (Icons.receipt_long_rounded, 'Add item', const Color(0xFF2EA66B), () => EntityEditScreen(spec: specItem)),
      if (Perms.canWrite(tInvoice)) (Icons.inventory_2_rounded, 'Add gST invoice', const Color(0xFFF08A24), () => EntityEditScreen(spec: specInvoice, prefill: {'invoiceDate': dateStr(today())})),
      if (Perms.canWrite(tPurchase)) (Icons.event_note_rounded, 'Add purchase (input credit)', const Color(0xFF8B6CF0), () => EntityEditScreen(spec: specPurchase, prefill: {'purDate': dateStr(today())})),
      if (Perms.canWrite(tNote)) (Icons.assignment_rounded, 'Add credit / debit note', const Color(0xFFE5484D), () => EntityEditScreen(spec: specNote, prefill: {'noteDate': dateStr(today())})),
      if (Perms.canWrite(tRet)) (Icons.payments_rounded, 'Add return', const Color(0xFF0EA5C6), () => EntityEditScreen(spec: specRet, prefill: {'dueDate': dateStr(today())})),

    ];
