import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../subscriptions/data/subscription_model.dart';
import '../../../settings/data/currency_provider.dart';

class ListBreakdown extends ConsumerStatefulWidget {
  final List<Subscription> subscriptions;

  const ListBreakdown({super.key, required this.subscriptions});

  @override
  ConsumerState<ListBreakdown> createState() => _ListBreakdownState();
}

class _ListBreakdownState extends ConsumerState<ListBreakdown> {
  int touchedIndex = -1;

  @override
  Widget build(BuildContext context) {
    if (widget.subscriptions.isEmpty) return const SizedBox.shrink();

    // Group by list and calculate monthly cost
    final listTotals = <String, double>{};
    double totalMonthly = 0;

    for (var sub in widget.subscriptions) {
      double monthlyCost = 0;
      
      double annualCost = 0;
      switch (sub.recurrencePeriod) {
        case 'Day':
          annualCost = sub.amount * 365 / sub.recurrenceFrequency;
          break;
        case 'Week':
          annualCost = sub.amount * 52 / sub.recurrenceFrequency;
          break;
        case 'Month':
          annualCost = sub.amount * 12 / sub.recurrenceFrequency;
          break;
        case 'Year':
          annualCost = sub.amount / sub.recurrenceFrequency;
          break;
        default:
          // Fallback to legacy
          switch (sub.billingCycle) {
            case BillingCycle.weekly:
              annualCost = sub.amount * 52;
              break;
            case BillingCycle.monthly:
              annualCost = sub.amount * 12;
              break;
            case BillingCycle.yearly:
              annualCost = sub.amount;
              break;
          }
      }
      monthlyCost = annualCost / 12;

      final listName = sub.listName ?? 'No List';
      listTotals[listName] = (listTotals[listName] ?? 0) + monthlyCost;
      totalMonthly += monthlyCost;
    }

    final sortedEntries = listTotals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    // Vibrant modern colors
    final List<Color> colors = [
      const Color(0xFFF72585), // Neon Pink
      const Color(0xFF7209B7), // Deep Purple
      const Color(0xFF3A0CA3), // Indigo
      const Color(0xFF4361EE), // Royal Blue
      const Color(0xFF4CC9F0), // Sky Blue
      const Color(0xFF06D6A0), // Mint Green
      const Color(0xFFFFD166), // Soft Yellow
    ];

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFF1C1C1E),
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.3),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          SizedBox(
            height: 220,
            child: PieChart(
              PieChartData(
                pieTouchData: PieTouchData(
                  touchCallback: (FlTouchEvent event, pieTouchResponse) {
                    setState(() {
                      if (!event.isInterestedForInteractions ||
                          pieTouchResponse == null ||
                          pieTouchResponse.touchedSection == null) {
                        touchedIndex = -1;
                        return;
                      }
                      touchedIndex = pieTouchResponse.touchedSection!.touchedSectionIndex;
                    });
                  },
                ),
                borderData: FlBorderData(show: false),
                sectionsSpace: 2, // Slight gap for modern look
                centerSpaceRadius: 50, // Larger center for thicker doughnut
                sections: List.generate(sortedEntries.length, (i) {
                  final entry = sortedEntries[i];
                  final isTouched = i == touchedIndex;
                  final fontSize = isTouched ? 16.0 : 12.0;
                  final radius = isTouched ? 45.0 : 35.0; // Thicker ring
                  final percentage = (entry.value / totalMonthly * 100).toStringAsFixed(1);
                  final color = colors[i % colors.length];

                  return PieChartSectionData(
                    color: color,
                    value: entry.value,
                    title: isTouched ? '${percentage}%' : '', // Only show text on touch
                    radius: radius,
                    titleStyle: TextStyle(
                      fontSize: fontSize,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                      shadows: isTouched ? [const Shadow(color: Colors.black54, blurRadius: 4)] : null,
                    ),
                  );
                }),
              ),
            ),
          ),
          const SizedBox(height: 32),
          // Legend
          Column(
            children: List.generate(sortedEntries.length, (i) {
              final entry = sortedEntries[i];
              final color = colors[i % colors.length];
              final percentage = (entry.value / totalMonthly * 100).toStringAsFixed(1);

              return Padding(
                padding: const EdgeInsets.only(bottom: 12.0),
                child: Row(
                  children: [
                    Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(6), // Pill shape
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: Text(
                        entry.key,
                        style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.05),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '$percentage%',
                        style: TextStyle(color: Colors.grey[400], fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 80,
                      child: Text(
                        NumberFormat.simpleCurrency(name: ref.watch(currencyProvider).code).format(entry.value),
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                        textAlign: TextAlign.right,
                      ),
                    ),
                  ],
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}
