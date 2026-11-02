import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../../../core/database/hive_service.dart';
import 'service_model.dart'; // Correct relative import

final serviceRepositoryProvider = Provider<ServiceRepository>((ref) {
  return ServiceRepository(HiveService.servicesBox);
});

class ServiceRepository {
  final Box<ServiceModel> _box;

  ServiceRepository(this._box);

  List<ServiceModel> getAllServices() {
    final marketCode = HiveService.settingsBox.get('selected_market_code_v1');
    final services = servicesForMarket(_box.values, marketCode as String?);
    services.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return services;
  }

  static List<ServiceModel> servicesForMarket(
    Iterable<ServiceModel> services,
    String? marketCode,
  ) {
    final worldwide = marketCode?.toUpperCase() == 'OTHER';
    return services
        .where(
          (service) =>
              worldwide ||
              service.isGlobal ||
              service.countryCode == marketCode,
        )
        .toList();
  }

  List<ServiceModel> searchServices(String query) {
    if (query.isEmpty) return getAllServices();
    final normalized = query.trim().toLowerCase();
    return getAllServices().where((service) {
      return service.name.toLowerCase().contains(normalized) ||
          service.keywords.any((keyword) => keyword.toLowerCase().contains(normalized));
    }).toList();
  }
}
