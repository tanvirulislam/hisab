import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/providers.dart';
import '../../../core/services/local_prefs.dart';
import '../../categories/domain/category.dart';
import '../../categories/presentation/category_providers.dart';
import '../data/firebase_ai_model.dart';
import '../data/speech_input.dart';
import '../domain/ai_transaction_parser.dart';
import '../domain/category_lexicon.dart';
import '../domain/rule_based_parser.dart';
import '../domain/transaction_text_parser.dart';

part 'voice_providers.g.dart';

/// The device recognizer. Tests override this with a scripted fake.
@Riverpod(keepAlive: true)
SpeechInput speechInput(Ref ref) => DeviceSpeechInput();

/// Whether the user turned "Understand with AI" on (D26).
@Riverpod(keepAlive: true)
class VoiceAiEnabled extends _$VoiceAiEnabled {
  @override
  bool build() => ref.watch(localPrefsProvider).getString(LocalPrefKeys.voiceAi) == '1';

  Future<void> set(bool on) async {
    await ref.read(localPrefsProvider).setString(LocalPrefKeys.voiceAi, on ? '1' : '0');
    state = on;
  }
}

/// The language model. Tests override this with a scripted fake.
@Riverpod(keepAlive: true)
AiTextModel aiTextModel(Ref ref) => FirebaseAiModel();

/// Swappable parser (D12): the AI one when the user turned it on (D26).
@Riverpod(keepAlive: true)
TransactionTextParser transactionTextParser(Ref ref) => ref.watch(voiceAiEnabledProvider)
    ? AiTransactionParser(ref.watch(aiTextModelProvider))
    : const RuleBasedBnEnParser();

/// Keywords for the active categories of one workspace.
@riverpod
Future<CategoryLexicon> voiceLexicon(Ref ref, String workspaceId) async {
  final expense = await ref.watch(workspaceCategoryTreeProvider(workspaceId, CategoryType.expense).future);
  final income = await ref.watch(workspaceCategoryTreeProvider(workspaceId, CategoryType.income).future);
  return CategoryLexicon.build([
    for (final n in [...expense, ...income]) ...[n.category, ...n.children],
  ]);
}
