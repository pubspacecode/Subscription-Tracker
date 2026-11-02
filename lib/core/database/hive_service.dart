import '../icloud/backup_store.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../../features/subscriptions/data/service_model.dart';
import '../../features/subscriptions/data/subscription_model.dart';
import '../../features/subscriptions/data/price_record.dart';
import '../../features/analytics/data/monthly_spend_record.dart';
import '../markets/supported_market.dart';
import '../../features/settings/data/subscription_list_model.dart';
import '../../features/settings/data/category_model.dart';
import '../../features/settings/data/payment_method_model.dart';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';

class HiveService {
  static const String subscriptionBoxName = 'subscriptions_v1';
  static const String settingsBoxName = 'settings_v1';
  static const String servicesBoxName = 'services_v1';
  static const String listsBoxName = 'subscription_lists_v1';
  static const String categoriesBoxName = 'categories_v1';
  static const String paymentMethodsBoxName = 'payment_methods_v1';
  static const String spendHistoryBoxName = 'spend_history_v1';

  static Future<void> init() async {
    await Hive.initFlutter();

    // Register Adapters
    if (!Hive.isAdapterRegistered(SubscriptionAdapter().typeId)) {
      Hive.registerAdapter(SubscriptionAdapter());
    }
    if (!Hive.isAdapterRegistered(BillingCycleAdapter().typeId)) {
      Hive.registerAdapter(BillingCycleAdapter());
    }
    if (!Hive.isAdapterRegistered(ServiceModelAdapter().typeId)) {
      Hive.registerAdapter(ServiceModelAdapter());
    }
    if (!Hive.isAdapterRegistered(SubscriptionListAdapter().typeId)) {
      Hive.registerAdapter(SubscriptionListAdapter());
    }
    if (!Hive.isAdapterRegistered(CategoryModelAdapter().typeId)) {
      Hive.registerAdapter(CategoryModelAdapter());
    }
    if (!Hive.isAdapterRegistered(PaymentMethodAdapter().typeId)) {
      Hive.registerAdapter(PaymentMethodAdapter());
    }
    if (!Hive.isAdapterRegistered(PriceRecordAdapter().typeId)) {
      Hive.registerAdapter(PriceRecordAdapter());
    }
    if (!Hive.isAdapterRegistered(MonthlySpendRecordAdapter().typeId)) {
      Hive.registerAdapter(MonthlySpendRecordAdapter());
    }

    // Open Boxes
    await Hive.openBox<Subscription>(subscriptionBoxName);
    await Hive.openBox(settingsBoxName);
    await Hive.openBox<ServiceModel>(servicesBoxName);
    final listsBox = await Hive.openBox<SubscriptionList>(listsBoxName);
    final categoriesBox = await Hive.openBox<CategoryModel>(categoriesBoxName);
    await Hive.openBox<PaymentMethod>(paymentMethodsBoxName);
    await Hive.openBox<MonthlySpendRecord>(spendHistoryBoxName);

    await BackupStore.recover();

    // Existing users keep their subscriptions. The service box is only a
    // replaceable search/parser catalog, so migrate it independently.
    final selectedMarket =
        settingsBox.get('selected_market_code_v1') as String?;
    if (selectedMarket != null) {
      await initializeCatalog(selectedMarket);
    }

    // Seed Lists if empty
    if (listsBox.isEmpty) {
      await listsBox.addAll([
        SubscriptionList.create(name: 'Personal', order: 0),
        SubscriptionList.create(name: 'Family', order: 1),
        SubscriptionList.create(name: 'Business', order: 2),
      ]);
    }

    // Seed Categories if empty
    if (categoriesBox.isEmpty) {
      await categoriesBox.addAll([
        CategoryModel.create(name: 'Streaming', order: 0),
        CategoryModel.create(name: 'Music', order: 1),
        CategoryModel.create(name: 'Gaming', order: 2),
        CategoryModel.create(name: 'Utilities', order: 3),
        CategoryModel.create(name: 'Other', order: 4),
      ]);
    }
  }

  static Box<Subscription> get subscriptionBox =>
      Hive.box<Subscription>(subscriptionBoxName);

  static Box<ServiceModel> get servicesBox =>
      Hive.box<ServiceModel>(servicesBoxName);

  static Box<SubscriptionList> get listsBox =>
      Hive.box<SubscriptionList>(listsBoxName);

  static Box<CategoryModel> get categoriesBox =>
      Hive.box<CategoryModel>(categoriesBoxName);

  static Box<PaymentMethod> get paymentMethodsBox =>
      Hive.box<PaymentMethod>(paymentMethodsBoxName);

  static Box get settingsBox => Hive.box(settingsBoxName);

  static Future<void> initializeCatalog(String marketCode) async {
    final market = SupportedMarket.byCode(marketCode);
    if (market == null) throw ArgumentError.value(marketCode, 'marketCode');
    const catalogVersion = '2026.10.27.1';
    if (settingsBox.get('catalog_version_v1') == catalogVersion &&
        settingsBox.get('catalog_market_code_v1') == market.code &&
        servicesBox.isNotEmpty) {
      return;
    }

    final List<dynamic> catalogRows;
    if (market.code == SupportedMarket.other.code) {
      catalogRows =
          jsonDecode(
                await rootBundle.loadString('assets/catalog/worldwide.json'),
              )
              as List<dynamic>;
    } else {
      final globalRows =
          jsonDecode(await rootBundle.loadString('assets/catalog/global.json'))
              as List<dynamic>;
      final marketRows =
          jsonDecode(
                await rootBundle.loadString(
                  'assets/catalog/${market.code}.json',
                ),
              )
              as List<dynamic>;
      catalogRows = [...globalRows, ...marketRows];
    }
    final models = catalogRows
        .map((row) => _catalogModel(row as Map<String, dynamic>))
        .toList();

    await servicesBox.clear();
    await servicesBox.putAll({
      for (final service in models) service.id: service,
    });
    await settingsBox.put('catalog_market_code_v1', market.code);
    await settingsBox.put('catalog_version_v1', catalogVersion);
  }

  static ServiceModel _catalogModel(Map<String, dynamic> row) {
    final categoryId = row['categoryId'] as String?;
    final icon = _categoryIcon(categoryId);
    final color = switch (categoryId) {
      'electricity' || 'gas_lpg' || 'water_sewer' => Colors.amber,
      'mobile_postpaid' || 'mobile_prepaid_auto' || 'broadband' => Colors.blue,
      'vehicle_insurance' ||
      'health_insurance' ||
      'life_disability_insurance' => Colors.teal,
      'public_transport_pass' || 'tolls_fastag' => Colors.deepOrange,
      _ => Colors.deepPurpleAccent,
    };
    return ServiceModel(
      id: row['id'] as String,
      name: row['name'] as String,
      colorValue: color.value,
      iconCodePoint: icon.codePoint,
      countryCode: row['countryCode'] as String?,
      categoryId: categoryId,
      keywords: (row['keywords'] as List<dynamic>? ?? const []).cast<String>(),
      isGlobal: row['isGlobal'] as bool? ?? false,
      logoAssetPath: row['logoAssetPath'] as String?,
    );
  }

  static IconData _categoryIcon(String? categoryId) => switch (categoryId) {
    'video_streaming' ||
    'live_tv_cable_dth' ||
    'sports_streaming' => Icons.movie,
    'music_streaming' || 'audio_podcasts' => Icons.music_note,
    'electricity' => Icons.bolt,
    'gas_lpg' => Icons.local_fire_department,
    'water_sewer' => Icons.water_drop,
    'mobile_postpaid' || 'mobile_prepaid_auto' => Icons.phone_iphone,
    'broadband' || 'landline_voip' => Icons.wifi,
    'health_insurance' ||
    'life_disability_insurance' ||
    'vehicle_insurance' => Icons.shield,
    'public_transport_pass' => Icons.directions_transit,
    'tolls_fastag' || 'parking' => Icons.toll,
    'fitness_membership' => Icons.fitness_center,
    'ai_tools' => Icons.auto_awesome,
    'cloud_storage_backup' => Icons.cloud,
    'productivity_software' || 'creative_software' => Icons.work,
    'education_apps' => Icons.school,
    'books_audiobooks' => Icons.menu_book,
    'security_privacy' || 'home_security' => Icons.security,
    'fitness_membership' || 'wellness_subscription' => Icons.fitness_center,
    'telehealth_therapy' => Icons.health_and_safety,
    'news_magazines' => Icons.newspaper,
    'social_membership' || 'creator_membership' => Icons.groups,
    'bank_account_fee' ||
    'investment_contribution' ||
    'business_saas' => Icons.account_balance,
    'food_delivery_membership' ||
    'meal_grocery_subscription' => Icons.restaurant,
    'dating_membership' => Icons.favorite,
    'travel_membership' => Icons.flight,
    'automotive_services' => Icons.directions_car,
    _ => Icons.autorenew,
  };

  static Box<MonthlySpendRecord> get spendHistoryBox =>
      Hive.box<MonthlySpendRecord>(spendHistoryBoxName);
}
