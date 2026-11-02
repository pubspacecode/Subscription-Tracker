import 'package:subscription_tracker/core/presentation/app_icons.dart';
import 'package:flutter/material.dart';
import 'package:hive/hive.dart';

part 'service_model.g.dart';

@HiveType(typeId: 2)
class ServiceModel extends HiveObject {
  @HiveField(0)
  final String id;

  @HiveField(1)
  final String name;

  @HiveField(2)
  final int colorValue; // Store color as int

  @HiveField(3)
  final int iconCodePoint; // Store IconData codePoint

  @HiveField(27)
  final String? countryCode;

  @HiveField(28)
  final String? categoryId;

  @HiveField(29)
  final List<String> keywords;

  @HiveField(30)
  final bool isGlobal;

  @HiveField(31)
  final String? logoAssetPath;

  ServiceModel({
    required this.id,
    required this.name,
    required this.colorValue,
    required this.iconCodePoint,
    this.countryCode,
    this.categoryId,
    this.keywords = const [],
    this.isGlobal = false,
    this.logoAssetPath,
  });

  Color get color => Color(colorValue);
  IconData get icon => AppIcons.fromCodePoint(iconCodePoint);
}
