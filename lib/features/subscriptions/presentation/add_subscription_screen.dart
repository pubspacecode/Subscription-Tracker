import '../../../../core/notifications/notification_service.dart';
import '../../../../core/services/image_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../application/subscription_parser_service.dart';
import '../application/statement_parser_service.dart';

import '../../../core/presentation/widgets/bounceable.dart';
import '../../../core/presentation/widgets/subscription_icon.dart';
import '../../paywall/data/premium_service.dart';
import '../data/subscription_model.dart';
import '../data/subscription_repository.dart';
import '../../../core/presentation/widgets/primary_button.dart';
import '../../../core/presentation/widgets/ios_status_dialog.dart';
import '../../../core/presentation/premium_feature_gate.dart';
import '../../../core/database/hive_service.dart';
import '../../settings/presentation/lists_screen.dart';
import '../../settings/presentation/categories_screen.dart';
import '../../settings/presentation/payment_methods_screen.dart';
import '../../settings/data/currency_provider.dart';

class AddSubscriptionScreen extends ConsumerStatefulWidget {
  final Subscription? subscription; // For editing in the future
  final String? initialName;
  final int? initialIconCodePoint;
  final int? initialColorValue;
  final String? initialCategory;
  final String? initialAmount;
  final DateTime? initialNextRenewalDate;
  final String? initialImagePath;
  final String? initialLogoAssetPath;
  final bool shouldParse;

  /// Photos or scanned pages to read subscription details from.
  final List<String> scanImagePaths;
  final bool isCustomSubscription;

  const AddSubscriptionScreen({
    super.key,
    this.subscription,
    this.initialName,
    this.initialIconCodePoint,
    this.initialColorValue,
    this.initialCategory,
    this.initialAmount,
    this.initialNextRenewalDate,
    this.initialImagePath,
    this.initialLogoAssetPath,
    this.shouldParse = false,
    this.scanImagePaths = const [],
    this.isCustomSubscription = false,
  });

  @override
  ConsumerState<AddSubscriptionScreen> createState() =>
      _AddSubscriptionScreenState();
}

class _AddSubscriptionScreenState extends ConsumerState<AddSubscriptionScreen> {
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _nameController;
  late TextEditingController _amountController;
  late TextEditingController _urlController;
  late TextEditingController _notesController;

  BillingCycle _billingCycle = BillingCycle.monthly;
  int _recurrenceFrequency = 1;
  String _recurrencePeriod = 'Month';
  String _category = 'Other'; // Default
  String _currency = 'USD'; // Default
  DateTime _nextRenewalDate = DateTime.now();
  bool _renewalDateEdited = false;
  bool _reminderEnabled = true;
  String? _paymentMethod = 'None';
  bool _isFreeTrial = false;
  String _listName = 'Personal'; // Default
  int? _iconCodePoint;
  int? _colorValue;
  String? _logoAssetPath;
  XFile? _imageFile;
  bool _isAnalyzing = false;

  final List<String> _notificationOptions = [
    'Same day',
    '1 day before',
    '2 days before',
    '3 days before',
    '1 week before',
  ];
  String _selectedNotificationOption = '1 day before';

  DateTime? _startDate;
  String _usageNotificationFrequency = 'Every 1 day';
  final List<String> _usageNotificationOptions = [
    'Every 1 day',
    'Every 2 days',
    'Every 3 days',
    'Every 1 week',
    'Every 2 weeks',
  ];

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: widget.subscription?.name ?? widget.initialName,
    );
    _amountController = TextEditingController(
      text: widget.subscription?.amount.toString(),
    );
    _urlController = TextEditingController(text: widget.subscription?.url);
    _notesController = TextEditingController(text: widget.subscription?.notes);

    _iconCodePoint =
        widget.subscription?.iconCodePoint ?? widget.initialIconCodePoint;
    _colorValue = widget.subscription?.colorValue ?? widget.initialColorValue;
    _logoAssetPath =
        widget.subscription?.logoAssetPath ?? widget.initialLogoAssetPath;

    if (widget.subscription?.imagePath != null) {
      _imageFile = XFile(widget.subscription!.imagePath!);
    } else if (widget.initialImagePath != null && !widget.shouldParse) {
      // A scanned receipt or statement is read, not used as the icon.
      _imageFile = XFile(widget.initialImagePath!);
    }

    if (widget.subscription != null) {
      _billingCycle = widget.subscription!.billingCycle;
      _category = widget.subscription!.category;
      _nextRenewalDate = widget.subscription!.nextRenewalOnOrAfter(
        DateTime.now(),
      );
      _reminderEnabled = widget.subscription!.reminderEnabled;
      _paymentMethod = widget.subscription!.paymentMethod ?? 'None';
      _isFreeTrial = widget.subscription!.isFreeTrial;
      _listName = widget.subscription!.listName ?? 'Personal';
      _currency = widget.subscription!.currency;
      _recurrenceFrequency = widget.subscription!.recurrenceFrequency;
      _recurrencePeriod = widget.subscription!.recurrencePeriod;
      _startDate = widget.subscription!.startDate;
      _usageNotificationFrequency =
          widget.subscription!.usageNotificationFrequency ?? 'Every 1 day';
      final days = widget.subscription!.renewalReminderDays;
      if (days == 0) {
        _selectedNotificationOption = 'Same day';
      } else if (days == 2)
        _selectedNotificationOption = '2 days before';
      else if (days == 3)
        _selectedNotificationOption = '3 days before';
      else if (days == 7)
        _selectedNotificationOption = '1 week before';
    } else {
      if (widget.initialCategory != null &&
          HiveService.categoriesBox.values.any(
            (category) => category.name == widget.initialCategory,
          )) {
        _category = widget.initialCategory!;
      }
      // Set defaults from Hive if available
      if (HiveService.listsBox.isNotEmpty) {
        _listName = HiveService.listsBox.values.first.name;
      }
      if (HiveService.categoriesBox.isNotEmpty) {
        // Optionally set first category, or keep 'Other'/Default
        // _category = HiveService.categoriesBox.values.first.name;
      }
      // Set default currency to preferrred currency
      final preferredCurrency = ref.read(currencyProvider);
      _currency = preferredCurrency.code;

      if (widget.initialAmount != null) {
        _amountController.text = widget.initialAmount!;
      }
      if (widget.initialNextRenewalDate != null) {
        _nextRenewalDate = widget.initialNextRenewalDate!;
      }

      if (widget.shouldParse && widget.scanImagePaths.isNotEmpty) {
        _isAnalyzing = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _analyzeImages(widget.scanImagePaths);
        });
      }
    }
  }

  /// Reads subscription details from photos or scanned pages. A statement
  /// or a list of subscriptions opens the review list; a single receipt or
  /// plan screen fills in this form.
  Future<void> _analyzeImages(List<String> paths) async {
    try {
      final result = await ref
          .read(subscriptionParserServiceProvider)
          .parseImages(
            paths,
            preferredCurrency: ref.read(currencyProvider).code,
          );
      if (!mounted) return;
      setState(() => _isAnalyzing = false);

      switch (result.kind) {
        case PhotoImportKind.statement:
        case PhotoImportKind.subscriptionList:
          context.push(
            '/detected_subscriptions',
            extra: StatementImportResult(
              transactions: const [],
              subscriptions: result.subscriptions,
              isDirectSubscriptionList:
                  result.kind == PhotoImportKind.subscriptionList,
              currencyMarkers: result.currencyMarkers,
            ),
          );
          return;
        case PhotoImportKind.statementWithoutMatches:
          await showIosMessageDialog(
            context,
            title: 'No subscriptions found',
            message:
                'Read ${result.transactionsRead} transactions, but none repeat on a regular schedule or come from a known subscription service. Photograph two or more months of the statement, or fill in the details below.',
          );
          return;
        case PhotoImportKind.nothing:
          await showIosMessageDialog(
            context,
            title: 'No details found',
            message:
                'No subscription details could be read from this photo. Try a sharper, well-lit photo of the receipt or plan screen, or fill in the details below.',
          );
          return;
        case PhotoImportKind.single:
          break;
      }

      final details = result.details;
      setState(() {
        if (details.name != null) _nameController.text = details.name!;
        if (details.amount != null) {
          final amount = details.amount!;
          _amountController.text = amount == amount.roundToDouble()
              ? amount.toStringAsFixed(0)
              : amount.toStringAsFixed(2);
        }
        if (details.currencyCode != null) _currency = details.currencyCode!;
        if (details.nextRenewal != null) _nextRenewalDate = details.nextRenewal!;
        if (details.service != null) {
          _iconCodePoint = details.service!.iconCodePoint;
          _colorValue = details.service!.colorValue;
          _logoAssetPath = details.service!.logoAssetPath ?? _logoAssetPath;
        }
        if (details.isFreeTrial) _isFreeTrial = true;
        final cycle = details.cycle;
        if (cycle != null) {
          _billingCycle = cycle.cycle;
          _recurrencePeriod = switch (cycle.cycle) {
            BillingCycle.weekly => 'Week',
            BillingCycle.monthly => 'Month',
            BillingCycle.yearly => 'Year',
          };
          _recurrenceFrequency = cycle.multiplier;
        }
      });
      final missing = [
        if (details.name == null) 'name',
        if (details.amount == null) 'amount',
        if (details.nextRenewal == null) 'renewal date',
      ];
      if (missing.isNotEmpty && mounted) {
        await showAppFeedback(
          context,
          'Couldn\u2019t read the ${missing.join(' or ')} from the photo. Please check the form.',
          title: 'Check the details',
        );
      }
    } catch (error) {
      debugPrint('Photo analysis failed: $error');
      if (mounted) {
        setState(() => _isAnalyzing = false);
        await showIosMessageDialog(
          context,
          title: 'Unable to read photo',
          message: 'The photo could not be read. Try again or fill in the details below.',
        );
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    _urlController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _selectDate(BuildContext context) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _nextRenewalDate,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365 * 5)),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            dialogTheme: DialogThemeData(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && picked != _nextRenewalDate) {
      setState(() {
        _nextRenewalDate = picked;
        _renewalDateEdited = true;
      });
    }
  }

  // Generic Picker Dialog with Rounded Corners
  void _showPicker({
    required String title,
    required List<String> items,
    required String selectedItem,
    required ValueChanged<String> onSelected,
    VoidCallback? onAddNew,
  }) {
    showDialog(
      context: context,
      builder: (context) {
        return Dialog(
          backgroundColor: const Color(0xFF1C1C1E),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          insetPadding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.6,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 20,
                    horizontal: 16,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (onAddNew != null)
                        GestureDetector(
                          onTap: () {
                            Navigator.pop(context);
                            onAddNew();
                          },
                          child: const Icon(Icons.add, color: Colors.purple),
                        ),
                    ],
                  ),
                ),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: items.length,
                    separatorBuilder: (ctx, index) =>
                        const Divider(height: 1, color: Color(0xFF2C2C2E)),
                    itemBuilder: (context, index) {
                      final item = items[index];
                      final isSelected = item == selectedItem;
                      return ListTile(
                        title: Text(
                          item,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                          ),
                        ),
                        trailing: isSelected
                            ? const Icon(
                                Icons.check,
                                color: Colors.purple,
                                size: 20,
                              )
                            : null,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 20,
                        ),
                        onTap: () {
                          onSelected(item);
                          Navigator.pop(context);
                        },
                      );
                    },
                  ),
                ),
                const SizedBox(height: 10),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showCustomBillingCyclePicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1C1C1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (BuildContext context) {
        int tempFrequency = _recurrenceFrequency;
        String tempPeriod = _recurrencePeriod;

        return StatefulBuilder(
          builder: (context, setModalState) {
            return Container(
              height: 350,
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Billing Cycle',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      GestureDetector(
                        onTap: () {
                          setState(() {
                            _recurrenceFrequency = tempFrequency;
                            _recurrencePeriod = tempPeriod;

                            // Update legacy billingCycle for backward compatibility
                            if (tempFrequency == 1) {
                              if (tempPeriod == 'Week') {
                                _billingCycle = BillingCycle.weekly;
                              } else if (tempPeriod == 'Year')
                                _billingCycle = BillingCycle.yearly;
                              else
                                _billingCycle = BillingCycle.monthly;
                            } else {
                              _billingCycle =
                                  BillingCycle.monthly; // Default fallback
                            }
                          });
                          Navigator.pop(context);
                        },
                        child: const Text(
                          'Done',
                          style: TextStyle(
                            color: Colors.purple,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Expanded(
                    child: Row(
                      children: [
                        // Frequency Picker
                        Expanded(
                          child: ListWheelScrollView.useDelegate(
                            itemExtent: 40,
                            perspective: 0.005,
                            diameterRatio: 1.2,
                            physics: const FixedExtentScrollPhysics(),
                            controller: FixedExtentScrollController(
                              initialItem: tempFrequency - 1,
                            ),
                            onSelectedItemChanged: (index) {
                              setModalState(() {
                                tempFrequency = index + 1;
                              });
                            },
                            childDelegate: ListWheelChildBuilderDelegate(
                              childCount: 24,
                              builder: (context, index) {
                                return Center(
                                  child: Text(
                                    '${index + 1}',
                                    style: TextStyle(
                                      color: (index + 1) == tempFrequency
                                          ? Colors.white
                                          : Colors.grey,
                                      fontSize: 20,
                                      fontWeight: (index + 1) == tempFrequency
                                          ? FontWeight.bold
                                          : FontWeight.normal,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                        // Period Picker
                        Expanded(
                          child: ListWheelScrollView.useDelegate(
                            itemExtent: 40,
                            perspective: 0.005,
                            diameterRatio: 1.2,
                            physics: const FixedExtentScrollPhysics(),
                            controller: FixedExtentScrollController(
                              initialItem: [
                                'Day',
                                'Week',
                                'Month',
                                'Year',
                              ].indexOf(tempPeriod),
                            ),
                            onSelectedItemChanged: (index) {
                              setModalState(() {
                                tempPeriod = [
                                  'Day',
                                  'Week',
                                  'Month',
                                  'Year',
                                ][index];
                              });
                            },
                            childDelegate: ListWheelChildBuilderDelegate(
                              childCount: 4,
                              builder: (context, index) {
                                final item = [
                                  'Day',
                                  'Week',
                                  'Month',
                                  'Year',
                                ][index];
                                final isSelected = item == tempPeriod;
                                return Center(
                                  child: Text(
                                    isSelected && tempFrequency > 1
                                        ? '${item}s'
                                        : item,
                                    style: TextStyle(
                                      color: isSelected
                                          ? Colors.white
                                          : Colors.grey,
                                      fontSize: 20,
                                      fontWeight: isSelected
                                          ? FontWeight.bold
                                          : FontWeight.normal,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showListPicker() {
    final lists = HiveService.listsBox.values.toList()
      ..sort((a, b) => a.order.compareTo(b.order));
    final items = lists.map((e) => e.name).toList();

    _showPicker(
      title: 'Select List',
      items: items,
      selectedItem: _listName,
      onSelected: (val) => setState(() => _listName = val),
      onAddNew: () => Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const ListsScreen())),
    );
  }

  void _showCategoryPicker() {
    final categories = HiveService.categoriesBox.values.toList()
      ..sort((a, b) => a.order.compareTo(b.order));
    final items = categories.map((e) => e.name).toList();

    _showPicker(
      title: 'Select Category',
      items: items,
      selectedItem: _category,
      onSelected: (val) => setState(() => _category = val),
      onAddNew: () => Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const CategoriesScreen())),
    );
  }

  void _showPaymentMethodPicker() {
    final methods = HiveService.paymentMethodsBox.values.toList();
    final items = ['None', ...methods.map((e) => e.name)];

    _showPicker(
      title: 'Payment Method',
      items: items,
      selectedItem: _paymentMethod ?? 'None',
      onSelected: (val) => setState(() => _paymentMethod = val),
      onAddNew: () => Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const PaymentMethodsScreen())),
    );
  }

  Future<void> _showNotificationPicker() async {
    if (!await PremiumAccess.require(context)) return;
    if (mounted) setState(() {});
    _showPicker(
      title: 'Notification',
      items: _notificationOptions,
      selectedItem: _selectedNotificationOption,
      onSelected: (val) => setState(() => _selectedNotificationOption = val),
    );
  }

  void _showCurrencyPicker() {
    showDialog(
      context: context,
      builder: (context) {
        String searchQuery = '';
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final filteredCurrencies = supportedCurrencies.where((c) {
              final query = searchQuery.toLowerCase();
              return c.code.toLowerCase().contains(query) ||
                  c.countryName.toLowerCase().contains(query);
            }).toList();

            return Dialog(
              backgroundColor: const Color(0xFF1C1C1E),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              insetPadding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.8,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(20, 20, 20, 10),
                      child: Text(
                        'Select Currency',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: TextField(
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          hintText: 'Search currency or country...',
                          hintStyle: TextStyle(
                            color: Colors.white.withOpacity(0.3),
                          ),
                          prefixIcon: const Icon(
                            Icons.search,
                            color: Colors.grey,
                            size: 20,
                          ),
                          filled: true,
                          fillColor: const Color(0xFF2C2C2E),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 0,
                          ),
                        ),
                        onChanged: (value) {
                          setDialogState(() {
                            searchQuery = value;
                          });
                        },
                      ),
                    ),
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: filteredCurrencies.length,
                        separatorBuilder: (ctx, index) =>
                            const Divider(height: 1, color: Color(0xFF2C2C2E)),
                        itemBuilder: (context, index) {
                          final currency = filteredCurrencies[index];
                          final isSelected = currency.code == _currency;
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 4,
                            ),
                            title: Text(
                              '${currency.code} ${currency.symbol}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            subtitle: Text(
                              currency.countryName,
                              style: TextStyle(
                                color: Colors.white.withOpacity(0.4),
                                fontSize: 12,
                              ),
                            ),
                            trailing: isSelected
                                ? const Icon(
                                    Icons.check_circle,
                                    color: Colors.purpleAccent,
                                    size: 24,
                                  )
                                : null,
                            onTap: () {
                              setState(() => _currency = currency.code);
                              Navigator.pop(context);
                            },
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _selectStartDate(BuildContext context) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _startDate ?? DateTime.now(),
      firstDate: DateTime.now().subtract(const Duration(days: 365 * 5)),
      lastDate: DateTime.now().add(const Duration(days: 365 * 5)),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            dialogTheme: DialogThemeData(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && picked != _startDate) {
      setState(() {
        _startDate = picked;
      });
    }
  }

  void _showUsageNotificationPicker() {
    _showPicker(
      title: 'Still using Notification',
      items: _usageNotificationOptions,
      selectedItem: _usageNotificationFrequency,
      onSelected: (val) => setState(() => _usageNotificationFrequency = val),
    );
  }

  Future<void> _pickImage() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(sheet, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(sheet, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    try {
      final image = await ImagePicker().pickImage(source: source);
      if (mounted && image != null) setState(() => _imageFile = image);
    } catch (_) {
      if (mounted) {
        await showAppFeedback(
          context,
          'Unable to open the camera or photo picker. Check access in device Settings.',
          title: 'Unable to open photos',
        );
      }
    }
  }

  Future<void> _saveSubscription() async {
    if (widget.isCustomSubscription && !await PremiumAccess.require(context)) {
      return;
    }
    if (!_formKey.currentState!.validate()) {
      await showIosMessageDialog(
        context,
        title: 'Missing Information',
        message: 'Please enter a Name and Amount for the subscription.',
      );
      return;
    }

    final repository = ref.read(subscriptionRepositoryProvider);
    final name = _nameController.text.trim();

    // 1. Check Free Tier Limit
    final currentCount = repository
        .getAllSubscriptions()
        .where((s) => s.isActive)
        .length;
    if ((widget.subscription == null || !widget.subscription!.isInBox) &&
        !PremiumService().isPremium &&
        currentCount >= PremiumService.freeActiveSubscriptionLimit) {
      if (!await PremiumAccess.require(context)) return;
    }

    // 2. Check for duplicate name (case-insensitive, exclude self if editing)
    final isDuplicate = repository.getAllSubscriptions().any(
      (s) =>
          s.name.toLowerCase() == name.toLowerCase() &&
          (widget.subscription == null || s.id != widget.subscription!.id),
    );

    if (isDuplicate) {
      final saveAnyway = await showAppConfirmationDialog(
        context,
        title: 'Duplicate Name',
        message: 'A subscription with this name already exists. Save anyway?',
        confirmLabel: 'Save Anyway',
      );
      if (saveAnyway == true) await _performSave();
    } else {
      await _performSave();
    }
  }

  bool _saving = false;
  Future<void> _performSave() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final isNew =
          widget.subscription == null || !widget.subscription!.isInBox;
      if (_reminderEnabled) await NotificationService().requestPermissions();

      final repository = ref.read(subscriptionRepositoryProvider);
      final name = _nameController.text.trim();
      final amount = double.tryParse(_amountController.text.trim()) ?? 0.0;

      // Map offset
      int daysBefore = 1;
      if (_selectedNotificationOption == 'Same day') {
        daysBefore = 0;
      } else if (_selectedNotificationOption == '1 day before')
        daysBefore = 1;
      else if (_selectedNotificationOption == '2 days before')
        daysBefore = 2;
      else if (_selectedNotificationOption == '3 days before')
        daysBefore = 3;
      else if (_selectedNotificationOption == '1 week before')
        daysBefore = 7;

      if (widget.subscription == null || !widget.subscription!.isInBox) {
        // Create new
        final newSubscription = Subscription.create(
          name: name,
          amount: amount,
          currency: _currency,
          billingCycle: _billingCycle,
          nextRenewalDate: _nextRenewalDate,
          category: _category,
          notes: _notesController.text.trim().isEmpty
              ? null
              : _notesController.text.trim(),
          reminderEnabled: _reminderEnabled,
          url: _urlController.text.trim().isEmpty
              ? null
              : _urlController.text.trim(),
          paymentMethod: _paymentMethod == 'None' ? null : _paymentMethod,
          isFreeTrial: _isFreeTrial,
          listName: _listName,
          iconCodePoint: _iconCodePoint,
          colorValue: _colorValue,
          logoAssetPath: _logoAssetPath,
          imagePath: await ImageStore.persist(_imageFile?.path),
          recurrenceFrequency: _recurrenceFrequency,
          recurrencePeriod: _recurrencePeriod,
          startDate: _startDate,
          usageNotificationFrequency: _usageNotificationFrequency,
          renewalReminderDays: daysBefore,
          isCustom: widget.isCustomSubscription,
        );

        await repository.addSubscription(newSubscription);
      } else {
        // Update existing logic
        // Edit a detached copy so the repository can still read the previous price.
        final edited = Subscription.fromJson(widget.subscription!.toJson());
        edited.name = name;
        edited.amount = amount;
        edited.currency = _currency;
        edited.billingCycle = _billingCycle;
        edited.nextRenewalDate = _renewalDateEdited
            ? _nextRenewalDate
            : widget.subscription!.nextRenewalDate;
        edited.category = _category;
        edited.notes = _notesController.text.trim().isEmpty
            ? null
            : _notesController.text.trim();
        edited.reminderEnabled = _reminderEnabled;
        edited.url = _urlController.text.trim().isEmpty
            ? null
            : _urlController.text.trim();
        edited.paymentMethod = _paymentMethod == 'None' ? null : _paymentMethod;
        edited.isFreeTrial = _isFreeTrial;
        edited.listName = _listName;
        edited.iconCodePoint = _iconCodePoint;
        edited.colorValue = _colorValue;
        edited.logoAssetPath = _logoAssetPath;
        edited.imagePath = await ImageStore.persist(_imageFile?.path);
        edited.recurrenceFrequency = _recurrenceFrequency;
        edited.recurrencePeriod = _recurrencePeriod;
        edited.startDate = _startDate;
        edited.usageNotificationFrequency = _usageNotificationFrequency;
        edited.renewalReminderDays = daysBefore;

        await repository.updateSubscription(edited);
      }

      if (!mounted) return;
      final reminderWarning = NotificationService().warning.value;
      if (reminderWarning != null && _reminderEnabled) {
        await showAppFeedback(
          context,
          'Saved. $reminderWarning',
          title: 'Subscription saved',
        );
      }
      if (!mounted) return;
      if (isNew) {
        // Adding: Go back (returns true to indicate success)
        context.pop(true);
      } else {
        // Editing: Go back to Details
        context.pop();
      }
    } catch (error) {
      if (mounted) {
        await showAppFeedback(
          context,
          'Could not save: $error',
          title: 'Could not save subscription',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF000000),
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, size: 20),
          onPressed: () => context.pop(),
        ),
        title: Text(
          widget.subscription?.isInBox == true
              ? 'Edit Subscription'
              : 'Add Details',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        bottom: _isAnalyzing
            ? const PreferredSize(
                preferredSize: Size.fromHeight(4),
                child: LinearProgressIndicator(
                  color: Colors.purpleAccent,
                  backgroundColor: Colors.transparent,
                ),
              )
            : null,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16.0, top: 8.0, bottom: 8.0),
            child: PrimaryButton(
              onPressed: _saving ? null : _saveSubscription,
              text: widget.subscription != null ? 'Submit' : 'Save',
              height: 36,
              width: 80,
              fontSize: 13,
              padding: const EdgeInsets.symmetric(horizontal: 0),
            ),
          ),
        ],
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 16.0),
          children: [
            // HEADING CARD
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF1C1C1E),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: _pickImage,
                    child: ListenableBuilder(
                      listenable: _nameController,
                      builder: (context, _) {
                        return SubscriptionIcon(
                          name: _nameController.text,
                          iconCodePoint:
                              _iconCodePoint ??
                              (_nameController.text.isEmpty &&
                                      _imageFile == null
                                  ? Icons.add.codePoint
                                  : null),
                          colorValue: _colorValue,
                          imagePath: _imageFile?.path,
                          logoAssetPath: _logoAssetPath,
                          size: 50,
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextFormField(
                          controller: _nameController,
                          style: const TextStyle(
                            fontSize: 18,
                            color: Colors.white,
                          ),
                          decoration: const InputDecoration(
                            hintText: 'Name',
                            hintStyle: TextStyle(color: Colors.grey),
                            border: InputBorder.none,
                            contentPadding: EdgeInsets.zero,
                            isDense: true,
                          ),
                          validator: (value) => value == null || value.isEmpty
                              ? 'Required'
                              : null,
                        ),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            GestureDetector(
                              onTap: _showCurrencyPicker,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(
                                    0xFF2C2C2E,
                                  ), // Match input field backgrounds
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: Colors.white.withOpacity(0.1),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      _currency, // Show code instead of just symbol for clarity
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Icon(
                                      Icons.keyboard_arrow_down,
                                      color: Colors.white.withOpacity(0.5),
                                      size: 16,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: TextFormField(
                                controller: _amountController,
                                style: const TextStyle(
                                  fontSize: 16,
                                  color: Colors.grey,
                                ),
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                inputFormatters: [
                                  FilteringTextInputFormatter.allow(
                                    RegExp(r'^\d+\.?\d{0,2}'),
                                  ),
                                ],
                                decoration: const InputDecoration(
                                  hintText: '0.00',
                                  hintStyle: TextStyle(color: Colors.grey),
                                  border: InputBorder.none,
                                  contentPadding: EdgeInsets.zero,
                                  isDense: true,
                                ),
                                validator: (value) {
                                  if (value == null || value.isEmpty) {
                                    return 'Required';
                                  }
                                  if (double.tryParse(value) == null ||
                                      !double.parse(value).isFinite ||
                                      double.parse(value) < 0) {
                                    return 'Invalid';
                                  }
                                  return null;
                                },
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // SCHEDULE CARD
            const Padding(
              padding: EdgeInsets.only(left: 12, bottom: 8),
              child: Text(
                'SCHEDULE',
                style: TextStyle(
                  color: Colors.grey,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFF1C1C1E),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                children: [
                  _buildRowItem(
                    'Start date',
                    trailing: InkWell(
                      onTap: () => _selectStartDate(context),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF3A3A3C),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          DateFormat(
                            'd MMM yyyy',
                          ).format(_startDate ?? DateTime.now()),
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                    ),
                  ),
                  _buildDivider(),
                  _buildRowItem(
                    'Payment date',
                    trailing: InkWell(
                      onTap: () => _selectDate(context),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF3A3A3C),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          DateFormat('d MMM yyyy').format(_nextRenewalDate),
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                    ),
                  ),
                  _buildDivider(),
                  _buildRowItem(
                    'Billing Cycle',
                    trailingText:
                        'Every ${_recurrenceFrequency > 1 ? '$_recurrenceFrequency ' : ''}${_recurrencePeriod.toLowerCase()}${_recurrenceFrequency > 1 ? 's' : ''}',
                    hasArrow: true,
                    onTap: _showCustomBillingCyclePicker,
                  ),
                  _buildDivider(),
                  _buildRowItem(
                    'Free Trial',
                    trailing: Transform.scale(
                      scale: 0.8,
                      child: Switch(
                        value: _isFreeTrial,
                        onChanged: (val) => setState(() => _isFreeTrial = val),
                        activeThumbColor: Colors.white,
                        activeTrackColor: Colors.deepPurple,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // DETAILS CARD
            // DETAILS CARD
            const Padding(
              padding: EdgeInsets.only(left: 12, bottom: 8),
              child: Text(
                'DETAILS',
                style: TextStyle(
                  color: Colors.grey,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFF1C1C1E),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                children: [
                  _buildRowItem(
                    'List',
                    trailingText: _listName,
                    hasArrow: true,
                    onTap: _showListPicker,
                  ),
                  _buildDivider(),
                  _buildRowItem(
                    'Category',
                    trailingText: _category,
                    hasArrow: true,
                    onTap: _showCategoryPicker,
                  ),
                  _buildDivider(),
                  _buildRowItem(
                    'Payment Method',
                    trailingText: _paymentMethod,
                    hasArrow: true,
                    onTap: _showPaymentMethodPicker,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // NOTIFICATION CARD
            // NOTIFICATION CARD
            const Padding(
              padding: EdgeInsets.only(left: 12, bottom: 8),
              child: Text(
                'NOTIFICATIONS',
                style: TextStyle(
                  color: Colors.grey,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFF1C1C1E),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                children: [
                  _buildRowItem(
                    'Renewal Notification',
                    trailingText: _selectedNotificationOption,
                    trailing: PremiumAccess.isPremium
                        ? null
                        : premiumLockIcon(size: 15),
                    hasArrow: true,
                    onTap: _showNotificationPicker,
                  ),
                  _buildDivider(),
                  _buildRowItem(
                    'Still using Notification',
                    trailingText: _usageNotificationFrequency,
                    hasArrow: true,
                    onTap: _showUsageNotificationPicker,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // URL & NOTES
            const Padding(
              padding: EdgeInsets.only(left: 12, bottom: 8),
              child: Text(
                'MORE DETAILS',
                style: TextStyle(
                  color: Colors.grey,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFF1C1C1E),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'Website',
                      style: TextStyle(
                        color: Colors.grey,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  TextFormField(
                    controller: _urlController,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(
                      hintText: 'www.websitename.com',
                      hintStyle: TextStyle(color: Colors.grey),
                      border: InputBorder.none,
                      isDense: true,
                    ),
                  ),
                  const Divider(height: 1, color: Color(0xFF2C2C2E)),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'Notes',
                      style: TextStyle(
                        color: Colors.grey,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  TextFormField(
                    controller: _notesController,
                    style: const TextStyle(color: Colors.white),
                    maxLines: null,
                    decoration: const InputDecoration(
                      hintText: 'Add notes...',
                      hintStyle: TextStyle(color: Colors.grey),
                      border: InputBorder.none,
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _buildRowItem(
    String title, {
    String? trailingText,
    Widget? trailing,
    bool hasArrow = false,
    VoidCallback? onTap,
  }) {
    return Bounceable(
      onTap: onTap,
      scaleFactor: 0.98,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 16),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (trailingText != null)
                    Flexible(
                      child: Text(
                        trailingText,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 16,
                        ),
                      ),
                    ),
                  if (trailing != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 5),
                      child: trailing,
                    ),
                  if (hasArrow)
                    const Padding(
                      padding: EdgeInsets.only(left: 8.0),
                      child: Icon(
                        Icons.chevron_right,
                        color: Colors.grey,
                        size: 20,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDivider() {
    return const Divider(
      height: 1,
      color: Color(0xFF2C2C2E),
      indent: 16,
      endIndent: 16,
    );
  }
}
