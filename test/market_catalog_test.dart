import 'package:flutter_test/flutter_test.dart';
import 'package:subscription_tracker/core/markets/supported_market.dart';
import 'package:subscription_tracker/features/subscriptions/data/service_model.dart';
import 'package:subscription_tracker/features/subscriptions/data/service_repository.dart';

void main() {
  group('Worldwide services option', () {
    test('is selectable without implying a default currency', () {
      expect(SupportedMarket.byCode('other'), SupportedMarket.other);
      expect(SupportedMarket.selectionOptions.first, SupportedMarket.other);
      expect(SupportedMarket.other.currencyCode, isNull);
      expect(SupportedMarket.other.currencySymbol, isNull);
    });

    test('shows worldwide services without country filtering', () {
      final services = [
        _service('global', isGlobal: true),
        _service('india', countryCode: 'IN'),
        _service('canada', countryCode: 'CA'),
      ];

      expect(
        ServiceRepository.servicesForMarket(services, 'OTHER'),
        hasLength(3),
      );
      expect(
        ServiceRepository.servicesForMarket(services, 'IN').map((s) => s.id),
        containsAll(['global', 'india']),
      );
      expect(
        ServiceRepository.servicesForMarket(services, 'IN').map((s) => s.id),
        isNot(contains('canada')),
      );
    });
  });
}

ServiceModel _service(
  String id, {
  String? countryCode,
  bool isGlobal = false,
}) => ServiceModel(
  id: id,
  name: id,
  colorValue: 0,
  iconCodePoint: 0,
  countryCode: countryCode,
  isGlobal: isGlobal,
);
