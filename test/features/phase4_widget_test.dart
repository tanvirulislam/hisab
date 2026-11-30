import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisab/app/shell.dart';
import 'package:hisab/core/database/app_database.dart';
import 'package:hisab/core/services/local_prefs.dart';
import 'package:hisab/features/budgets/presentation/widgets/budget_widgets.dart';
import 'package:hisab/features/notifications/domain/notification_plan.dart';
import 'package:hisab/features/voice/data/speech_input.dart';

import '../helpers/app_harness.dart';
import '../helpers/fakes.dart';
import 'reports/dashboard_reports_widget_test.dart' show seed;

Future<List<TransactionRow>> _rows(WidgetTester tester, AppDatabase db) async =>
    (await tester.runAsync(() => db.select(db.transactions).get()))!;

Future<void> _openMore(WidgetTester tester, String item) async {
  await tester.tap(find.byType(AppNavItem).at(4));
  await settle(tester);
  await tester.tap(find.text(item));
  await settle(tester);
}

void main() {
  const tall = Size(432, 1400);

  testWidgets('budget: add, live utilization, alert, dashboard card (§12, §5.1)', (tester) async {
    final notifications = RecordingNotifications();
    await pumpHisab(tester, logicalSize: tall, seed: seed, notifications: notifications);
    // No budget yet: the dashboard only prompts.
    expect(find.text('মাসিক বাজেট ঠিক করুন'), findsOneWidget);

    await _openMore(tester, 'বাজেট');
    expect(find.text('এই মাসে কোনো বাজেট নেই'), findsOneWidget);
    await tester.tap(find.byType(AppNavItem).at(2)); // Add opens the budget sheet here (D21)
    await settle(tester);
    await tester.tap(find.text('বাজার ও মুদি'));
    await tester.enterText(find.byType(TextField), '400');
    await tester.tap(find.text('সংরক্ষণ করুন'));
    await settle(tester);

    // Personal grocery: ৳350 (fish) of ৳400 = 87%, a warning.
    expect(find.text('৳৪০০ এর মধ্যে ৳৩৫০'), findsOneWidget);
    expect(find.text('৮৭%'), findsOneWidget);
    expect(find.text('৳৫০ বাকি'), findsWidgets);
    expect(notifications.permissionRequests, 1, reason: 'asked when the first budget is created');
    final alert = notifications.shown.single;
    expect(alert.title, 'বাজেট সতর্কতা: বাজার ও মুদি');
    expect(alert.payload, NoticePayload.budgets);

    expect(find.text('পরিবার'), findsNothing, reason: 'no workspace switcher (D14)');

    // Dashboard: remaining budget card.
    await tester.tap(find.byType(BackButton));
    await settle(tester);
    await tester.tap(find.byType(AppNavItem).at(0));
    await settle(tester);
    expect(find.text('এই মাসে বাকি বাজেট'), findsOneWidget);
    // D24: no per-budget tiles on Home; a category row's % is its budget use,
    // not its share of the month's spending (350 of 930 would be 37%).
    expect(find.byType(BudgetTile), findsNothing);
    await scrollTo(tester, find.text('এই মাসে সবচেয়ে বেশি খরচ'));
    expect(find.text('৮৭%'), findsOneWidget);
    expect(find.text('৩৭%'), findsNothing);

    // Reports, month view: the same budget use. Day view: no monthly budget %.
    await tester.tap(find.text('রিপোর্ট').last);
    await settle(tester);
    await scrollTo(tester, find.text('বাজার ও মুদি'));
    expect(find.text('৮৭%'), findsOneWidget);
    expect(find.text('৩৭%'), findsNothing);
    await tester.drag(find.byType(ListView).first, const Offset(0, 3000)); // back to the top
    await settle(tester);
    await tester.tap(find.text('দিন'));
    await settle(tester);
    await scrollTo(tester, find.text('বাজার ও মুদি'));
    expect(find.text('৮৭%'), findsNothing);
    // The same alert is not repeated.
    expect(notifications.shown, hasLength(1));
  });

  testWidgets('voice: microphone text → two proposals → confirm saves both (§9)', (tester) async {
    final speech = ScriptedSpeech(script: 'আজকে বাজারে মাছ কিনেছি ৩৫০ টাকা আর সবজি কিনেছি ১৫০ টাকা');
    final db = await pumpHisab(tester, logicalSize: tall, speech: speech);
    await tester.tap(find.text('ভয়েস'));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('voice-mic')));
    await settle(tester);
    expect(speech.lastLocale, 'bn_BD');
    expect(find.text(speech.script), findsOneWidget, reason: 'recognised text is displayed');

    await tester.tap(find.text('পরবর্তী'));
    await settle(tester);
    expect(find.byKey(const ValueKey('proposal-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('proposal-1')), findsOneWidget);
    expect(find.textContaining('মাছ'), findsWidgets);
    expect(await _rows(tester, db), isEmpty, reason: 'nothing is saved before confirming');

    await tester.tap(find.text('২টি সংরক্ষণ করুন'));
    await settleBrief(tester);
    final rows = await _rows(tester, db);
    expect(rows.map((r) => r.amountPaisa).toList()..sort(), [15000, 35000]);
    expect(rows.every((r) => r.source == 'voice'), isTrue);
    expect(find.text('২টি লেনদেন সংরক্ষিত হয়েছে'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5)); // let the toast close itself
    expect(find.text('২টি লেনদেন সংরক্ষিত হয়েছে'), findsNothing);
  });

  testWidgets('voice: permission denied still allows typing; items can be left out', (tester) async {
    final speech = ScriptedSpeech(failure: SpeechFailure.permissionDenied);
    final db = await pumpHisab(tester, logicalSize: tall, speech: speech);
    await tester.tap(find.text('ভয়েস'));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('voice-mic')));
    await settle(tester);
    expect(find.textContaining('মাইক্রোফোনের অনুমতি'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('voice-text')), 'রিকশা ৫০ টাকা আর চা ২০ টাকা');
    await tester.pump(); // rebuild so Continue is enabled
    await tester.tap(find.text('পরবর্তী'));
    await settle(tester);
    // Leave the tea out.
    await scrollTo(tester, find.byKey(const ValueKey('proposal-1')));
    await tester.tap(find.descendant(of: find.byKey(const ValueKey('proposal-1')), matching: find.byType(Checkbox)));
    await settle(tester);
    await tester.tap(find.text('১টি সংরক্ষণ করুন'));
    await settle(tester);
    final rows = await _rows(tester, db);
    expect(rows.single.amountPaisa, 5000);
  });

  testWidgets('voice: AI is off until turned on in settings, then it reads the sentence (D26)', (tester) async {
    final ai = ScriptedAiModel(
      answer: '{"items": [{"type": "expense", "amount": 1500, "category": "c1", '
          '"date": "2026-11-21", "note": "বাজার", "source": "বাজার দেড় হাজার", "sure": true}]}',
    );
    final db = await pumpHisab(tester, logicalSize: tall, ai: ai);

    Future<void> say(String sentence) async {
      await tester.tap(find.byType(AppNavItem).at(0));
      await settle(tester);
      await tester.tap(find.text('ভয়েস'));
      await settle(tester);
      await tester.enterText(find.byKey(const ValueKey('voice-text')), sentence);
      await tester.pump();
      await tester.tap(find.text('পরবর্তী'));
      await settle(tester);
    }

    await say('রিকশা ৫০ টাকা');
    expect(ai.calls, isEmpty, reason: 'nothing is sent while the setting is off');
    await tester.tap(find.byType(BackButton));
    await settle(tester);
    await tester.tap(find.byType(CloseButton)); // the voice screen is a full-screen dialog
    await settle(tester);

    await _openMore(tester, 'সেটিংস');
    await scrollTo(tester, find.text('AI দিয়ে বোঝা'));
    await tester.tap(find.text('AI দিয়ে বোঝা'));
    await settle(tester);
    await tester.tap(find.byType(BackButton));
    await settle(tester);

    await say('বাজার দেড় হাজার');
    expect(ai.calls, hasLength(1));
    expect(find.textContaining('AI-এর সাথে যোগাযোগ'), findsNothing);
    await tester.tap(find.text('১টি সংরক্ষণ করুন'));
    await settle(tester);
    expect((await _rows(tester, db)).single.amountPaisa, 150000);
  });

  testWidgets('voice: if AI cannot be reached the rules read it and say so (D26)', (tester) async {
    final ai = ScriptedAiModel(error: Exception('offline'));
    final prefs = InMemoryLocalPrefs({LocalPrefKeys.voiceAi: '1'});
    await pumpHisab(tester, logicalSize: tall, ai: ai, prefs: prefs);
    await tester.tap(find.text('ভয়েস'));
    await settle(tester);
    await tester.enterText(find.byKey(const ValueKey('voice-text')), 'রিকশা ৫০ টাকা');
    await tester.pump();
    await tester.tap(find.text('পরবর্তী'));
    await settle(tester);
    expect(ai.calls, hasLength(1));
    expect(find.textContaining('AI-এর সাথে যোগাযোগ'), findsOneWidget);
    expect(find.byKey(const ValueKey('proposal-0')), findsOneWidget);
  });

  testWidgets('settings: reminder needs permission and schedules two weeks (§15)', (tester) async {
    final notifications = RecordingNotifications()..permitted = false;
    await pumpHisab(tester, logicalSize: tall, notifications: notifications);
    await _openMore(tester, 'সেটিংস');
    await scrollTo(tester, find.text('দৈনিক রিমাইন্ডার'));
    await tester.tap(find.text('দৈনিক রিমাইন্ডার'));
    await settleBrief(tester);
    expect(find.textContaining('নোটিফিকেশন বন্ধ'), findsOneWidget);
    expect(notifications.scheduled.keys.where((id) => id < NoticeIds.monthlySummary), isEmpty);

    notifications.permitted = true;
    await tester.tap(find.text('দৈনিক রিমাইন্ডার'));
    await settle(tester);
    final reminders = notifications.scheduled.values.where((n) => n.id < NoticeIds.monthlySummary).toList();
    expect(reminders, hasLength(NoticeIds.reminderDays));
    expect(reminders.first.title, 'আজকের খরচ লিখেছেন?');
    expect(reminders.map((n) => n.at!.hour).toSet(), {21});
    // The monthly summary is on by default.
    expect(notifications.scheduled[NoticeIds.monthlySummary]?.payload, 'summary:202611');
  });
}
