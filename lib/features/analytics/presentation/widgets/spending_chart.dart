import '../../analytics_engine.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../subscriptions/data/subscription_model.dart';
import '../../../settings/data/currency_provider.dart';

class SpendingChart extends ConsumerStatefulWidget {
  final List<Subscription> subscriptions;

  const SpendingChart({super.key, required this.subscriptions});

  @override
  ConsumerState<SpendingChart> createState() => _SpendingChartState();
}

class _SpendingChartState extends ConsumerState<SpendingChart> {
  int _projectionMonths = 6; // Default to 6 months

  @override
  Widget build(BuildContext context) {
    if (widget.subscriptions.isEmpty) return const SizedBox.shrink();

    final selectedCurrency = ref.watch(currencyProvider);

    // Calculate monthly spending for the selected months
    final now = DateTime.now();
    final monthlyData = AnalyticsEngine.projectedMonths(
      widget.subscriptions,
      now,
      _projectionMonths,
    );

    // Find max value for Y-axis
    double maxY = 0;
    monthlyData.forEach((_, value) {
      if (value > maxY) maxY = value;
    });
    // Add some buffer
    maxY = maxY * 1.2;
    if (maxY == 0) maxY = 100;

    return Container(
      height: 320, // Increased height for filter
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1C1C1E),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Spending Projection',
                style: TextStyle(color: Colors.grey[400], fontSize: 12),
              ),
              // Filter Toggle
              Container(
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    _buildFilterOption(6, '6M'),
                    _buildFilterOption(12, '1Y'),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Expanded(
            child: BarChart(
              BarChartData(
                alignment: BarChartAlignment.spaceAround,
                maxY: maxY,
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) => Colors.purple,
                    getTooltipItem: (group, groupIndex, rod, rodIndex) {
                      return BarTooltipItem(
                        NumberFormat.simpleCurrency(
                          name: selectedCurrency.code,
                        ).format(rod.toY),
                        const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      );
                    },
                  ),
                ),
                titlesData: FlTitlesData(
                  show: true,
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (value, meta) {
                        final index = value.toInt();
                        if (index < 0 || index >= _projectionMonths) {
                          return const SizedBox.shrink();
                        }

                        // Show fewer labels if 12 months
                        if (_projectionMonths == 12 && index % 2 != 0) {
                          return const SizedBox.shrink();
                        }

                        final date = DateTime(now.year, now.month + index, 1);
                        return Padding(
                          padding: const EdgeInsets.only(top: 8.0),
                          child: Text(
                            DateFormat('MMM').format(date),
                            style: const TextStyle(
                              color: Colors.grey,
                              fontSize: 10,
                            ),
                          ),
                        );
                      },
                      reservedSize: 30,
                    ),
                  ),
                  leftTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                ),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: maxY / 5,
                  getDrawingHorizontalLine: (value) {
                    return FlLine(
                      color: Colors.white.withOpacity(
                        0.05,
                      ), // Softer grid lines
                      strokeWidth: 1,
                      dashArray: [5, 5], // Modern dashed lines
                    );
                  },
                ),
                borderData: FlBorderData(show: false),
                barGroups: List.generate(_projectionMonths, (index) {
                  return BarChartGroupData(
                    x: index,
                    barRods: [
                      BarChartRodData(
                        toY: monthlyData[index] ?? 0,
                        gradient: const LinearGradient(
                          // Sleek gradient bar
                          colors: [Color(0xFF9D4EDD), Color(0xFF48CAE4)],
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                        ),
                        width: _projectionMonths == 12
                            ? 12
                            : 20, // Slightly thicker bars
                        borderRadius: BorderRadius.circular(
                          6,
                        ), // Fully rounded corners
                        backDrawRodData: BackgroundBarChartRodData(
                          show: true,
                          toY: maxY,
                          color: Colors.white.withOpacity(
                            0.03,
                          ), // Subtle background track
                        ),
                      ),
                    ],
                  );
                }),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterOption(int months, String label) {
    final isSelected = _projectionMonths == months;
    return GestureDetector(
      onTap: () => setState(() => _projectionMonths = months),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF2C2C2E) : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : Colors.grey,
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }
}
