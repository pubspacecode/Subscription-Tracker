import 'package:flutter/material.dart';

import '../../../core/markets/supported_market.dart';
import '../../../core/presentation/widgets/ios_status_dialog.dart';
import '../../settings/data/currency_provider.dart';

class MarketSelectionScreen extends StatefulWidget {
  const MarketSelectionScreen({super.key, required this.onSelected});

  final Future<void> Function(SupportedMarket market, Currency currency)
  onSelected;

  @override
  State<MarketSelectionScreen> createState() => _MarketSelectionScreenState();
}

class _MarketSelectionScreenState extends State<MarketSelectionScreen> {
  late SupportedMarket? _selected = SupportedMarket.other;
  late Currency _selectedCurrency = deviceDefaultCurrency();
  bool _saving = false;

  Future<void> _continue() async {
    final market = _selected;
    if (market == null || _saving) return;
    setState(() => _saving = true);
    try {
      await widget.onSelected(market, _selectedCurrency);
    } catch (_) {
      if (mounted) {
        await showAppFeedback(
          context,
          'Could not save your country. Please try again.',
          title: 'Could not save country',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        title: const Text('Service suggestions'),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 18, 24, 14),
              child: Column(
                children: [
                  const Icon(Icons.public, size: 42, color: Color(0xFF9C91FF)),
                  const SizedBox(height: 14),
                  const Text(
                    'Start with services from around the world',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Worldwide services are selected by default. Choose a country to focus suggestions on local and global providers. You can change this anytime in Settings.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFFAAA7B4),
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.separated(
                itemCount: SupportedMarket.selectionOptions.length,
                itemBuilder: (context, index) {
                  final market = SupportedMarket.selectionOptions[index];
                  final selected = market.code == _selected?.code;
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 5,
                    ),
                    minVerticalPadding: 10,
                    title: Text(
                      market.name,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFF4F2FA),
                      ),
                    ),
                    subtitle: Text(
                      market.code == SupportedMarket.other.code
                          ? 'Browse providers from all included countries'
                          : 'Focus suggestions on ${market.name} and global providers',
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.3,
                        color: Color(0xFFAAA7B4),
                      ),
                    ),
                    trailing: selected
                        ? const Icon(
                            Icons.check_circle,
                            color: Color(0xFF9C91FF),
                          )
                        : null,
                    onTap: _saving
                        ? null
                        : () => setState(() {
                            _selected = market;
                          }),
                  );
                },
                separatorBuilder: (context, index) => const Divider(
                  height: 1,
                  indent: 24,
                  endIndent: 24,
                  color: Color(0xFF34323B),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<Currency>(
                    initialValue: _selectedCurrency,
                    isExpanded: true,
                    menuMaxHeight: 420,
                    decoration: const InputDecoration(
                      labelText: 'Display currency',
                      prefixIcon: Icon(Icons.currency_exchange_rounded),
                      filled: true,
                      border: OutlineInputBorder(),
                    ),
                    items: supportedCurrencies
                        .map(
                          (currency) => DropdownMenuItem(
                            value: currency,
                            child: Text(
                              '${currency.code} ${currency.symbol}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: _saving
                        ? null
                        : (currency) {
                            if (currency != null) {
                              setState(() => _selectedCurrency = currency);
                            }
                          },
                  ),
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      'Independent of your service suggestions; change it anytime in Settings.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Color(0xFFAAA7B4), fontSize: 12),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _saving || _selected == null
                          ? null
                          : _continue,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF9C91FF),
                        foregroundColor: const Color(0xFF19152D),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                      child: Text(_saving ? 'Setting up…' : 'Continue'),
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
}
