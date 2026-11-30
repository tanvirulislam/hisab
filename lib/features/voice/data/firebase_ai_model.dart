import 'package:firebase_ai/firebase_ai.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';

import '../domain/ai_transaction_parser.dart';

/// Gemini through Firebase AI Logic on the no-cost Spark plan (D26).
///
/// Firebase is set up on first use only, so nothing AI-related runs while the
/// setting is off. The app is sideloaded, so App Check uses the debug
/// provider: each install prints a token to logcat once, which must be added
/// in the Firebase console (App Check → Manage debug tokens).
class FirebaseAiModel implements AiTextModel {
  FirebaseAiModel();

  static const String modelName = 'gemini-3.8-flash';

  Future<FirebaseAI>? _ai;

  static Future<FirebaseAI> _start() async {
    await Firebase.initializeApp();
    await FirebaseAppCheck.instance.activate(providerAndroid: const AndroidDebugProvider());
    return FirebaseAI.googleAI();
  }

  @override
  Future<String> generateJson({
    required String instructions,
    required String input,
    required Map<String, Object?> schema,
  }) async {
    final FirebaseAI ai;
    try {
      ai = await (_ai ??= _start());
    } on Object {
      _ai = null; // e.g. no google-services.json: try again next time
      rethrow;
    }
    final model = ai.generativeModel(
      model: modelName,
      systemInstruction: Content.system(instructions),
      generationConfig: GenerationConfig(
        responseMimeType: 'application/json',
        responseJsonSchema: schema,
        // Reading one sentence needs little reasoning; keep it quick.
        thinkingConfig: ThinkingConfig.withThinkingLevel(ThinkingLevel.low),
      ),
    );
    final response = await model.generateContent([Content.text(input)]);
    final text = response.text;
    if (text == null || text.isEmpty) throw const FormatException('The model returned no text.');
    return text;
  }
}
