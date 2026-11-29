import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/utils/money.dart';
import 'package:hisab/features/transactions/data/drift_transaction_repository.dart';
import 'package:hisab/features/transactions/domain/drafts.dart';
import 'package:hisab/features/transactions/domain/ledger_entry.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/test_db.dart';

void main() {
  testWidgets('a filter that is on shows as a chip; removing it shows everything again (D25)', (tester) async {
    await pumpHisab(tester, logicalSize: const Size(432, 960), seed: (db) async {
      final repo = DriftTransactionRepository(db);
      final p = (await workspaceOfType(db, 'personal')).id;
      final acc = (await firstAccountOf(db, p)).id;
      Future<void> add(int taka, String key, String note) async => repo.createEntry(EntryDraft(
          type: EntryType.expense, workspaceId: p, accountId: acc, amount: Money.fromTaka(taka),
          categoryId: (await categoryByKey(db, key)).id, description: note, occurredAt: testNow));
      await add(120, 'grocery', 'চাল');
      await add(500, 'health', 'উপহার');
    });

    await tester.tap(find.text('ইতিহাস'));
    await settle(tester);
    expect(find.textContaining('উপহার'), findsOneWidget);
    expect(find.byType(InputChip), findsNothing);

    // Filter by Grocery (what "View transactions" in Reports does).
    await tester.tap(find.byTooltip('ফিল্টার'));
    await settle(tester);
    await tester.tap(find.byType(DropdownButtonFormField<String?>).first);
    await settle(tester);
    await tester.tap(find.text('বাজার ও মুদি').last);
    await settle(tester);
    await tester.tap(find.text('প্রয়োগ করুন'));
    await settle(tester);

    expect(find.byType(InputChip), findsOneWidget);
    expect(find.descendant(of: find.byType(InputChip), matching: find.text('বাজার ও মুদি')), findsOneWidget);
    expect(find.textContaining('উপহার'), findsNothing, reason: 'the gift is outside the filter');

    // Remove the chip: the gift is back and the chip is gone.
    await tester.tap(find.descendant(of: find.byType(InputChip), matching: find.byIcon(Icons.clear)));
    await settle(tester);
    expect(find.byType(InputChip), findsNothing);
    expect(find.textContaining('উপহার'), findsOneWidget);
  });
}
