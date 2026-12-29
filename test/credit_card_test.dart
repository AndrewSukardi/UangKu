import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:UangKu/services/notification_service.dart';
import 'package:UangKu/core/providers/notification_providers.dart';
import 'package:UangKu/core/database/app_database.dart';
import 'package:UangKu/features/form_data/transaction_form_data.dart';

void main() {
  late AppDatabase db;
  late int card, cash;
  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    card = await db.walletsDao.addWallet(
      name: 'Test card',
      type: WalletType.creditCard,
      currency: 'IDR',
      statementDay: 25,
      dueDay: 10,
      creditLimitMinor: 5000000,
    );
    cash = await db.walletsDao.addWallet(
      name: 'Funding',
      type: WalletType.bank,
      currency: 'IDR',
    );
  });
  tearDown(() => db.close());

  Future<WalletBalance> balance(DateTime date) async =>
      (await db.walletsDao.getWalletBalance(card, asOf: date))!;
  Future<int> charge(int value, DateTime date) => db.transactionsDao.addEntry(
    type: TxType.expense,
    walletId: card,
    amountMinor: value,
    occurredAt: date,
  );
  Future<int> pay(int value, DateTime date) => db.transactionsDao.addTransfer(
    fromWalletId: cash,
    toWalletId: card,
    amountMinor: value,
    occurredAt: date,
  );

  test(
    'payment save rechecks the remaining bill even with new unbilled spending',
    () async {
      final now = DateTime.now();
      final close = DateTime(
        now.year,
        now.day >= 25 ? now.month : now.month - 1,
        25,
      );
      await charge(2000000, close);
      await charge(400000, DateTime(close.year, close.month, 26));
      final idr = (await db.select(db.currencies).get()).firstWhere(
        (c) => c.code == 'IDR',
      );
      final payment = CardPaymentFormData((_) => idr)
        ..setWallet(cash, WalletType.bank, 'IDR')
        ..selectCard(card, idr, (await balance(now)).paymentDueMinor);
      addTearDown(payment.dispose);
      expect(payment.amountEntry.displayText, '2.000.000');
      await pay(500000, now);
      await expectLater(
        payment.save(db.transactionsDao, db.plansDao),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('exceeds'),
          ),
        ),
      );
      expect((await balance(now)).paymentDueMinor, 1500000);
    },
  );

  testWidgets('Android schedules once and only cancels obsolete card alerts', (
    tester,
  ) async {
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    final messenger = tester.binding.defaultBinaryMessenger;
    final pending = <Map<dynamic, dynamic>>[
      {'id': 10000, 'payload': 'other'},
    ];
    var schedules = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'pendingNotificationRequests':
          return pending;
        case 'getActiveNotifications':
          return [
            {'id': 10001, 'title': 'Still visible'},
          ];
        case 'zonedSchedule':
          pending.add(call.arguments as Map<dynamic, dynamic>);
          schedules++;
          return null;
        case 'cancel':
          pending.removeWhere((r) => r['id'] == call.arguments['id']);
          return null;
        default:
          return true;
      }
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final now = DateTime.now();
    final alerts = [
      (
        walletId: card,
        name: 'Bank',
        due: DateTime(now.year + 1, 2, 1),
        at: DateTime(now.year + 1, 1, 25, 9),
      ),
    ];
    await NotificationService.syncCardAlerts(alerts);
    await NotificationService.syncCardAlerts(alerts);
    expect(schedules, 1);
    expect(pending.last['id'], 10002);
    expect(pending.last['timeZoneName'], 'Etc/UTC');
    final inbox = NotificationInbox.reconcile(
      active: await NotificationService.activeNotifications(),
      pending: await NotificationService.pendingNotifications(),
      saved: null,
      now: now,
    );
    expect(inbox.recent.single.title, 'Still visible');
    expect(inbox.upcoming.first.at, alerts.first.at);
    expect(inbox.upcoming.first.body, pending.last['body']);
    expect(
      DateTime.parse(
        pending.last['scheduledDateTimeISO8601'] as String,
      ).isAtSameMomentAs(alerts.first.at),
      isTrue,
    );
    await NotificationService.syncCardAlerts([]);
    expect(pending.single['payload'], 'other');
    final afterPayment = NotificationInbox.reconcile(
      active: await NotificationService.activeNotifications(),
      pending: await NotificationService.pendingNotifications(),
      saved: inbox.encode(),
      now: now,
    );
    expect(afterPayment.upcoming.single.id, 10000);
    expect(afterPayment.recent.single.title, 'Still visible');
  });

  test(
    'cutoff is inclusive, payments and refunds reduce the bill and unpaid debt rolls over',
    () async {
      await charge(2000000, DateTime(2025, 12, 25, 23, 59, 59));
      await charge(400000, DateTime(2025, 12, 26));
      await pay(500000, DateTime(2026, 1, 2));
      await db.transactionsDao.addEntry(
        type: TxType.income,
        walletId: card,
        amountMinor: 100000,
        occurredAt: DateTime(2026, 1, 3),
      );
      expect((await balance(DateTime(2025, 12, 24))).usedCreditMinor, 0);
      final closed = await balance(DateTime(2025, 12, 25));
      expect(closed.paymentDueMinor, 2000000);
      expect(closed.dueDate, DateTime(2026, 1, 10));
      final partial = await balance(DateTime(2026, 1, 3));
      expect(partial.paymentDueMinor, 1400000);
      expect(partial.usedCreditMinor, 1800000);
      expect((await balance(DateTime(2026, 1, 24))).paymentDueMinor, 1400000);
      expect((await balance(DateTime(2026, 1, 25))).paymentDueMinor, 1800000);
    },
  );

  test('short months and leap day close on the last calendar day', () async {
    await db.walletsDao.updateWallet(
      card,
      const WalletsCompanion(statementDay: Value(31), dueDay: Value(15)),
    );
    await charge(100, DateTime(2024, 2, 1));
    expect((await balance(DateTime(2024, 2, 28))).paymentDueMinor, 0);
    final feb = await balance(DateTime(2024, 2, 29));
    expect(feb.statementDate, DateTime(2024, 2, 29));
    expect(feb.paymentDueMinor, 100);
    expect(feb.dueDate, DateTime(2024, 3, 15));
    expect(
      (await balance(DateTime(2025, 3, 1))).statementDate,
      DateTime(2025, 2, 28),
    );
  });

  test(
    'multiple offsets, edited due date, partial and full payment, archive and remove',
    () async {
      final dao = db.creditCardsDao;
      final now = DateTime(2026, 1, 1);
      Future<List<DateTime>> alerts() async =>
          (await dao.watchPaymentAlerts(asOf: now).first)
              .where((a) => a.due.month == 1 && a.due.year == 2026)
              .map((a) => a.at)
              .toList();
      await charge(500, DateTime(2025, 12, 20));
      await charge(600, DateTime(2025, 12, 26));
      expect(await alerts(), isEmpty);
      await dao.saveReminder(walletId: card, event: CardEvent.statement);
      await dao.setDueReminders(card, {7, 5, 3});
      expect(await alerts(), [
        for (final day in [3, 5, 7]) DateTime(2026, 1, day, 9),
      ]);
      await db.walletsDao.updateWallet(
        card,
        const WalletsCompanion(dueDay: Value(12)),
      );
      await dao.setDueReminders(card, {3});
      await pay(200, now);
      expect(await alerts(), [DateTime(2026, 1, 9, 9)]);
      await pay(300, now);
      expect(await alerts(), isEmpty);
      expect((await balance(now)).paymentDueMinor, 0);
      expect(
        (await dao.watchPaymentAlerts(asOf: now).first).first.at,
        DateTime(2026, 2, 9, 9),
      );
      await db.walletsDao.setArchived(card, true);
      expect(await dao.watchPaymentAlerts(asOf: now).first, isEmpty);
      await dao.setDueReminders(card, {});
      expect(
        (await dao.watchReminders(card).first).single.event,
        CardEvent.statement,
      );
    },
  );

  test(
    'CIMB conversion example and statement-based schedule retain monthly anchors',
    () {
      final converted = buildInstallmentSchedule(
        principal: 600000,
        termMonths: 6,
        purchaseDate: DateTime(2026, 1, 10),
        statementDay: 18,
        timing: CardInstallmentTiming.conversion,
      );
      expect(converted.map((l) => l.chargeDate).take(3), [
        '2026-01-10',
        '2026-01-19',
        '2026-02-19',
      ]);
      expect(converted.every((l) => l.total == 100000), isTrue);
      final lines = buildInstallmentSchedule(
        principal: 1000001,
        termMonths: 3,
        purchaseDate: DateTime(2026, 1, 31),
        statementDay: 31,
        interests: const [
          InstallmentInterest(fromMonth: 1, toMonth: 3, rateBp: 125),
        ],
        fees: const [
          InstallmentFee(fromMonth: 1, toMonth: 1, amountMinor: 5000),
        ],
      );
      expect(lines.map((l) => l.chargeDate), [
        '2026-01-31',
        '2026-02-28',
        '2026-03-31',
      ]);
      expect(lines.map((l) => l.total), [350833, 345833, 345835]);
      expect(
        buildInstallmentSchedule(
          principal: 100,
          termMonths: 2,
          purchaseDate: DateTime(2026, 1, 26),
          statementDay: 25,
          timing: CardInstallmentTiming.followingStatement,
        ).first.chargeDate,
        '2026-03-25',
      );
    },
  );

  test(
    'only posted installments enter the bill, all remaining principal uses credit',
    () async {
      final now = DateTime.now();
      final close = DateTime(
        now.year,
        now.day >= 25 ? now.month : now.month - 1,
        25,
      );
      final category = (await db.select(db.categories).get()).firstWhere(
        (c) => c.type == CategoryType.expense,
      );
      final form = TransactionFormData()
        ..setWallet(card, WalletType.creditCard, 'IDR', statementDay: 25)
        ..setCategory(category.id)
        ..dateField.value = close
        ..amount.value = 600000
        ..setUseInstallment(true)
        ..termCtrl.text = '6';
      addTearDown(form.dispose);
      await form.save(db.transactionsDao, db.plansDao);
      expect(await db.plansDao.postDueCardPayments(), 0);
      final current = await balance(now);
      expect(current.paymentDueMinor, 100000);
      expect(current.reservedMinor, 500000);
      expect(current.usedCreditMinor, 600000);
      expect(
        (await db.creditCardsDao.watchCards().first).single.availableMinor,
        4400000,
      );
      await pay(100000, now);
      expect((await balance(now)).paymentDueMinor, 0);
      expect((await balance(now)).usedCreditMinor, 500000);
      await db.creditCardsDao.setDueReminders(card, {3});
      final alerts = await db.creditCardsDao
          .watchPaymentAlerts(asOf: now)
          .first;
      expect(alerts.first.due, DateTime(close.year, close.month + 2, 10));
    },
  );
}
