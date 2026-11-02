import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:subscription_tracker/core/database/hive_service.dart';
import 'package:subscription_tracker/core/icloud/backup_store.dart';
import 'package:subscription_tracker/features/subscriptions/data/subscription_model.dart';
import 'package:subscription_tracker/features/subscriptions/data/price_record.dart';
import 'package:subscription_tracker/features/subscriptions/data/subscription_repository.dart';
import 'package:subscription_tracker/features/settings/data/category_model.dart';
import 'package:subscription_tracker/features/settings/data/payment_method_model.dart';
import 'package:subscription_tracker/features/settings/data/subscription_list_model.dart';
import 'package:subscription_tracker/features/analytics/data/monthly_spend_record.dart';

Subscription record(String id, {double amount = 10}) => Subscription(
  id: id,
  name: id,
  amount: amount,
  currency: 'USD',
  billingCycle: BillingCycle.monthly,
  nextRenewalDate: DateTime(2026, 12, 31),
  category: 'Other',
  createdAt: DateTime(2026, 1, 1),
);
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('restore_');
    Hive.init(dir.path);
    if (!Hive.isAdapterRegistered(SubscriptionAdapter().typeId)) {
      Hive.registerAdapter(SubscriptionAdapter());
    }
    if (!Hive.isAdapterRegistered(BillingCycleAdapter().typeId)) {
      Hive.registerAdapter(BillingCycleAdapter());
    }
    if (!Hive.isAdapterRegistered(PriceRecordAdapter().typeId)) {
      Hive.registerAdapter(PriceRecordAdapter());
    }
    if (!Hive.isAdapterRegistered(CategoryModelAdapter().typeId)) {
      Hive.registerAdapter(CategoryModelAdapter());
    }
    if (!Hive.isAdapterRegistered(PaymentMethodAdapter().typeId)) {
      Hive.registerAdapter(PaymentMethodAdapter());
    }
    if (!Hive.isAdapterRegistered(SubscriptionListAdapter().typeId)) {
      Hive.registerAdapter(SubscriptionListAdapter());
    }
    if (!Hive.isAdapterRegistered(MonthlySpendRecordAdapter().typeId)) {
      Hive.registerAdapter(MonthlySpendRecordAdapter());
    }
    await Hive.openBox<Subscription>(HiveService.subscriptionBoxName);
    await Hive.openBox(HiveService.settingsBoxName);
    await Hive.openBox<CategoryModel>(HiveService.categoriesBoxName);
    await Hive.openBox<SubscriptionList>(HiveService.listsBoxName);
    await Hive.openBox<PaymentMethod>(HiveService.paymentMethodsBoxName);
    await Hive.openBox<MonthlySpendRecord>(HiveService.spendHistoryBoxName);
    await HiveService.subscriptionBox.put('original', record('original'));
    await HiveService.settingsBox.put('preferred_currency_code', 'INR');
    await HiveService.settingsBox.put(
      'premium_purchase_evidence',
      'private-proof',
    );
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  Map<String, dynamic> incoming() => {
    'version': 4,
    'subscriptions': [record('restored').toJson()],
    'preferences': {'preferred_currency_code': 'USD'},
  };
  test(
    'malformed backup leaves all original data and settings untouched',
    () async {
      final data = incoming();
      data['subscriptions'][0]['amount'] = double.nan;
      await expectLater(BackupStore.restore(data), throwsFormatException);
      expect(HiveService.subscriptionBox.keys, ['original']);
      expect(HiveService.settingsBox.get('preferred_currency_code'), 'INR');
    },
  );
  test('failure midway through commit restores data and preferences', () async {
    await expectLater(
      BackupStore.restore(
        incoming(),
        beforeCommit: () async {
          throw StateError('interrupted');
        },
      ),
      throwsStateError,
    );
    expect(HiveService.subscriptionBox.keys, ['original']);
    expect(HiveService.settingsBox.get('preferred_currency_code'), 'INR');
    expect(HiveService.settingsBox.containsKey(BackupStore.journalKey), false);
  });
  test('successful restore preserves private purchase evidence', () async {
    await BackupStore.restore(incoming());
    expect(HiveService.subscriptionBox.keys, ['restored']);
    expect(HiveService.settingsBox.get('preferred_currency_code'), 'USD');
    expect(
      HiveService.settingsBox.get('premium_purchase_evidence'),
      'private-proof',
    );
    expect(
      (await BackupStore.snapshot(
        includeImages: false,
      ))['preferences'].toString(),
      isNot(contains('private-proof')),
    );
  });
  test(
    'startup recovers the journal after a simulated process interruption',
    () async {
      final old = await BackupStore.snapshot(includeImages: false);
      await HiveService.settingsBox.put(
        BackupStore.journalKey,
        jsonEncode(old),
      );
      await HiveService.subscriptionBox.clear();
      await BackupStore.recover();
      expect(HiveService.subscriptionBox.keys, ['original']);
      expect(
        HiveService.settingsBox.containsKey(BackupStore.journalKey),
        false,
      );
    },
  );
  test(
    'repository records the previous price when editing detached data',
    () async {
      final edited = Subscription.fromJson(
        HiveService.subscriptionBox.get('original')!.toJson(),
      )..amount = 20;
      await SubscriptionRepository(
        HiveService.subscriptionBox,
      ).updateSubscription(edited);
      expect(
        HiveService.subscriptionBox
            .get('original')!
            .priceHistory!
            .single
            .amount,
        10,
      );
    },
  );
  test('fourth entry and reactivation cannot bypass the free limit', () async {
    final repo = SubscriptionRepository(HiveService.subscriptionBox);
    for (var i = 0; i < 2; i++) {
      await repo.addSubscription(record('new$i'));
    }
    await expectLater(repo.addSubscription(record('fourth')), throwsStateError);
    final inactive = record('inactive')..isActive = false;
    await repo.addSubscription(inactive);
    final active = Subscription.fromJson(inactive.toJson())..isActive = true;
    await expectLater(repo.updateSubscription(active), throwsStateError);
    expect(HiveService.subscriptionBox.get('inactive')!.isActive, false);
  });

  test(
    'custom subscription creation is Premium-only even when inactive',
    () async {
      final custom = record('custom')..isCustom = true;
      custom.isActive = false;
      await expectLater(
        SubscriptionRepository(
          HiveService.subscriptionBox,
        ).addSubscription(custom),
        throwsA(isA<StateError>()),
      );
      expect(HiveService.subscriptionBox.containsKey('custom'), isFalse);
    },
  );
}
