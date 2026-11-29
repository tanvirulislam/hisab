import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/utils/money.dart';
import 'package:hisab/features/accounts/domain/account.dart';
import 'package:hisab/features/transactions/presentation/transaction_providers.dart';
import 'package:hisab/features/workspaces/domain/workspace.dart';

Account _acc(String id, AccountType type, int order) => Account(
      id: id,
      workspaceId: 'p',
      name: id,
      type: type,
      openingBalance: Money.zero,
      isActive: true,
      sortOrder: order,
    );

void main() {
  group('defaultEntryAccountId (D23)', () {
    test('is the first account in list order, whatever was used last', () {
      final accounts = [
        _acc('salary', AccountType.bank, 0),
        _acc('savings', AccountType.savings, 1),
        _acc('bkash', AccountType.bkash, 2),
      ];
      expect(defaultEntryAccountId(accounts), 'salary');
    });

    test('skips savings accounts', () {
      expect(
        defaultEntryAccountId([
          _acc('savings', AccountType.savings, 0),
          _acc('bkash', AccountType.bkash, 1),
        ]),
        'bkash',
      );
    });

    test('falls back to a savings account when that is all there is', () {
      expect(defaultEntryAccountId([_acc('savings', AccountType.savings, 0)]), 'savings');
    });

    test('is null with no accounts', () {
      expect(defaultEntryAccountId(const []), isNull);
    });
  });

  test('default workspace is the single Personal workspace', () {
    const d = EntryDefaults();
    expect(d.defaultWorkspaceId(const []), isNull);
    expect(
      d.defaultWorkspaceId([Workspace(id: 'p', name: 'Personal', type: WorkspaceType.personal, createdAt: DateTime(2026))]),
      'p',
    );
  });
}
