import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../data/constants.dart';
import '../theme/app_colors.dart';

/// One line of a [MeasurementTrendChart], oldest point first.
typedef MeasurementLine = ({Color color, List<({DateTime day, double cm})> points});

/// The history of one measurement, or of its left and right side, on a real
/// time axis: two entries a month apart sit further apart than two a day
/// apart. Needs at least two different days.
class MeasurementTrendChart extends StatelessWidget {
  const MeasurementTrendChart({super.key, required this.lines, this.height = 150});

  final List<MeasurementLine> lines;
  final double height;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppColors>()!;
    final locale = Localizations.localeOf(context).toString();
    final drawn = [
      for (final line in lines)
        if (line.points.isNotEmpty) line,
    ];
    final days = [for (final line in drawn) for (final p in line.points) p.day]..sort();
    final first = days.first;
    double x(DateTime day) => day.difference(first).inDays.toDouble();
    final values = [for (final line in drawn) for (final p in line.points) p.cm];
    final low = values.reduce(math.min);
    final high = values.reduce(math.max);
    // A round step with the edges on it, so every label says where its line is.
    final step = const [0.5, 1.0, 2.0, 5.0, 10.0, 20.0, 50.0]
        .firstWhere((s) => s >= (high - low) / 3, orElse: () => 100);
    final bottom = ((low - step / 2) / step).floor() * step;
    final top = ((high + step / 2) / step).ceil() * step;
    final labels = TextStyle(color: colors.mut, fontSize: 10);

    return Column(
      children: [
        SizedBox(
          height: height,
          child: LineChart(
            LineChartData(
              minX: 0,
              maxX: math.max(1, x(days.last)),
              minY: bottom,
              maxY: top,
              gridData: FlGridData(
                drawVerticalLine: false,
                horizontalInterval: step,
                getDrawingHorizontalLine: (_) => FlLine(color: colors.line, strokeWidth: 1),
              ),
              borderData: FlBorderData(show: false),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(),
                rightTitles: const AxisTitles(),
                bottomTitles: const AxisTitles(),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 34,
                    interval: step,
                    getTitlesWidget: (value, _) => Text(fmt(value), style: labels),
                  ),
                ),
              ),
              lineTouchData: LineTouchData(
                touchTooltipData: LineTouchTooltipData(
                  getTooltipColor: (_) => colors.card2,
                  getTooltipItems: (spots) => [
                    for (final spot in spots)
                      LineTooltipItem(
                        '${fmt(spot.y)} cm\n${DateFormat.yMMMd(locale).format(first.add(Duration(days: spot.x.round())))}',
                        TextStyle(color: spot.bar.color, fontWeight: FontWeight.w700, fontSize: 12),
                      ),
                  ],
                ),
              ),
              lineBarsData: [
                for (final line in drawn)
                  LineChartBarData(
                    spots: [for (final p in line.points) FlSpot(x(p.day), p.cm)],
                    color: line.color,
                    barWidth: 2.5,
                    dotData: FlDotData(
                      getDotPainter: (spot, percent, bar, index) =>
                          FlDotCirclePainter(radius: 3.5, color: line.color, strokeColor: line.color),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        Padding(
          padding: const EdgeInsets.only(left: 34),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // shrink rather than collide when the text size is large
              for (final day in [first, days.last])
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(DateFormat.yMd(locale).format(day), style: labels),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
