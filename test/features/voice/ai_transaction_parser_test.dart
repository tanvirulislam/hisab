import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/core/constants/default_categories.dart';
import 'package:hisab/core/utils/local_date.dart';
import 'package:hisab/core/utils/money.dart';
import 'package:hisab/features/transactions/domain/ledger_entry.dart';
import 'package:hisab/features/voice/domain/ai_transaction_parser.dart';
import 'package:hisab/features/voice/domain/category_lexicon.dart';
import 'package:hisab/features/voice/domain/rule_based_parser.dart';
import 'package:hisab/features/voice/domain/transaction_text_parser.dart';

import '../../helpers/fakes.dart';
import 'rule_based_parser_test.dart' show seededCategories;

class _SilentModel implements AiTextModel {
  @override
  Future<String> generateJson({
    required String instructions,
    required String input,
    required Map<String, Object?> schema,
  }) => Completer<String>().future;
}

void main() {
  final today = LocalDate(2026, 11, 21);
  final lexicon = CategoryLexicon.build(seededCategories());
  final ctx = ParseContext(today: today, lexicon: lexicon);

  String keyOf(String id) => 'c${lexicon.categories.indexWhere((c) => c.id == id) + 1}';
  final child = lexicon.categories.firstWhere((c) => c.isSubcategory);

  Map<String, Object?> item({
    String type = 'expense',
    Object? amount = 350,
    String? category,
    String date = '2026-11-20',
    bool sure = true,
  }) => {
    'type': type,
    'amount': amount,
    'category': category ?? keyOf(child.id),
    'date': date,
    'note': 'মাছ',
    'source': 'মাছ ৩৫০',
    'sure': sure,
  };

  Future<List<ParsedProposal>> parse(List<Map<String, Object?>> items) =>
      AiTransactionParser(ScriptedAiModel(answer: jsonEncode({'items': items}))).parse('মাছ ৩৫০', ctx);

  test('a good answer becomes a proposal, with a subcategory under its parent', () async {
    final p = (await parse([item(amount: 350.5)])).single;
    expect(p.type, EntryType.expense);
    expect(p.amount, const Money(35050));
    expect(p.categoryId, child.parentId);
    expect(p.subcategoryId, child.id);
    expect(p.date, LocalDate(2026, 11, 20));
    expect(p.needsReview, isFalse);
  });

  test('only the sentence, the date and category names are sent', () async {
    final model = ScriptedAiModel();
    await AiTransactionParser(model).parse('চা ২০', ctx);
    final call = model.calls.single;
    expect(call.input, contains('2026-11-21'));
    expect(call.input, contains('"চা ২০"'));
    for (final c in lexicon.categories.where((c) => c.id.length > 8)) {
      expect(call.input, isNot(contains(c.id)), reason: 'IDs are replaced by short keys');
    }
  });

  test('unusable fields are replaced and flagged, never trusted', () async {
    final result = await parse([
      item(amount: -5),
      item(amount: 'lots'),
      item(category: 'c999'),
      item(type: 'income'), // an expense category for income
      item(date: '2026-12-01'), // future
      item(date: '2026-02-30'), // not a date
      item(sure: false),
    ]);
    expect(result[0].amount, isNull);
    expect(result[1].amount, isNull);
    expect(result[2].categoryId, lexicon.fallbackFor(ctx.lexicon.categories.first.type));
    expect(result[2].subcategoryId, isNull);
    expect(result[3].type, EntryType.income);
    expect(
      lexicon.categories.firstWhere((c) => c.id == result[3].categoryId).systemKey,
      SystemCategoryKeys.otherIncome,
    );
    expect(result[4].date, today);
    expect(result[5].date, today);
    expect(result.every((p) => p.needsReview), isTrue);
  });

  test('at most ${AiTransactionParser.maxItems} items', () async {
    expect(await parse(List.generate(50, (_) => item())), hasLength(AiTransactionParser.maxItems));
  });

  test('bad JSON, a timeout and an error all fall back to the rules', () async {
    final primaries = [
      AiTransactionParser(ScriptedAiModel(answer: 'sorry')),
      AiTransactionParser(ScriptedAiModel(answer: '{"nothing": 1}')),
      AiTransactionParser(ScriptedAiModel(error: Exception('quota'))),
      AiTransactionParser(_SilentModel(), timeout: const Duration(milliseconds: 10)),
    ];
    for (final primary in primaries) {
      final outcome = await parseWithFallback(primary, const RuleBasedBnEnParser(), 'রিকশা ৫০ টাকা', ctx);
      expect(outcome.usedFallback, isTrue);
      expect(outcome.proposals.single.amount, const Money(5000));
    }
  });
}
