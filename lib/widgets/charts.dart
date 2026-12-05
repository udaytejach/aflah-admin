import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Vertical bar chart with hover tooltips and gridlines.
class BarChart extends StatelessWidget {
  final List<double> values;
  final List<String> labels; // one per bar (tooltip + sparse axis labels)
  final String Function(double) format;
  final double height;
  final Color color;

  const BarChart({
    super.key,
    required this.values,
    required this.labels,
    required this.format,
    this.height = 220,
    this.color = AppColors.primary,
  });

  @override
  Widget build(BuildContext context) {
    final maxV = values.fold<double>(0, math.max);
    final top = maxV <= 0 ? 1.0 : _niceCeil(maxV);
    final labelEvery = math.max(1, (values.length / 7).ceil());

    return SizedBox(
      height: height,
      child: Column(
        children: [
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 64,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (var i = 4; i >= 0; i--)
                        Text(
                          _short(top * i / 4),
                          style: AppText.sans(
                            10.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Stack(
                    children: [
                      Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          for (var i = 0; i < 5; i++)
                            Container(height: 1, color: AppColors.border),
                        ],
                      ),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          for (var i = 0; i < values.length; i++)
                            Expanded(
                              child: Tooltip(
                                message: '${labels[i]}\n${format(values[i])}',
                                child: Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: values.length > 40 ? 0.5 : 2,
                                  ),
                                  child: FractionallySizedBox(
                                    heightFactor: (values[i] / top).clamp(
                                      0.0,
                                      1.0,
                                    ),
                                    alignment: Alignment.bottomCenter,
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: color,
                                        borderRadius:
                                            const BorderRadius.vertical(
                                              top: Radius.circular(3),
                                            ),
                                      ),
                                    ),
                                  ),
                                ),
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
          const SizedBox(height: 6),
          SizedBox(
            height: 16,
            child: Row(
              children: [
                const SizedBox(width: 72),
                for (var i = 0; i < values.length; i++)
                  Expanded(
                    child: i % labelEvery == 0
                        ? OverflowBox(
                            minWidth: 0,
                            maxWidth: 60,
                            child: Text(
                              labels[i],
                              textAlign: TextAlign.center,
                              style: AppText.sans(
                                10.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          )
                        : const SizedBox(),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static double _niceCeil(double v) {
    final exp = math.pow(10, (math.log(v) / math.ln10).floor()).toDouble();
    for (final m in [1, 2, 2.5, 5, 10]) {
      if (m * exp >= v) return m * exp;
    }
    return 10 * exp;
  }

  static String _short(double v) {
    if (v >= 1000) {
      final k = v / 1000;
      return '${k.toStringAsFixed(k >= 10 || k == k.roundToDouble() ? 0 : 1)}k';
    }
    return v.toStringAsFixed(0);
  }
}

/// Horizontal ranked bars: label, bar, value.
class HBarList extends StatelessWidget {
  final List<(String, double)> items;
  final String Function(double) format;
  final Color color;
  const HBarList({
    super.key,
    required this.items,
    required this.format,
    this.color = AppColors.primary,
  });

  @override
  Widget build(BuildContext context) {
    final maxV = items.fold<double>(0, (m, e) => math.max(m, e.$2));
    return Column(
      children: [
        for (final (label, v) in items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.sans(13, weight: FontWeight.w600),
                      ),
                    ),
                    Text(
                      format(v),
                      style: AppText.sans(13, weight: FontWeight.w700),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: maxV == 0 ? 0 : v / maxV,
                    minHeight: 7,
                    color: color,
                    backgroundColor: AppColors.primarySoft,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Donut chart with a legend.
class DonutChart extends StatelessWidget {
  final List<(String, double, Color)> slices;
  final String Function(double) format;
  final String centerLabel;
  const DonutChart({
    super.key,
    required this.slices,
    required this.format,
    this.centerLabel = '',
  });

  static const palette = [
    AppColors.primary,
    AppColors.accent,
    Color(0xFF4B6B8A),
    Color(0xFF6B8F71),
    Color(0xFFC46A4E),
    Color(0xFF8E7CA6),
  ];

  @override
  Widget build(BuildContext context) {
    final total = slices.fold<double>(0, (s, e) => s + e.$2);
    final chart = SizedBox(
      width: 150,
      height: 150,
      child: CustomPaint(
        painter: _DonutPainter([for (final s in slices) (s.$2, s.$3)], total),
        child: Center(
          child: Text(
            centerLabel,
            textAlign: TextAlign.center,
            style: AppText.sans(13, weight: FontWeight.w700),
          ),
        ),
      ),
    );
    final legend = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (label, v, c) in slices)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: c,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    style: AppText.sans(12.5),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${format(v)} · ${total == 0 ? 0 : (v / total * 100).round()}%',
                  style: AppText.sans(12.5, weight: FontWeight.w700),
                ),
              ],
            ),
          ),
      ],
    );
    return LayoutBuilder(
      builder: (context, c) => c.maxWidth < 420
          ? Column(children: [chart, const SizedBox(height: 14), legend])
          : Row(
              children: [
                chart,
                const SizedBox(width: 22),
                Expanded(child: legend),
              ],
            ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  final List<(double, Color)> slices;
  final double total;
  _DonutPainter(this.slices, this.total);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final stroke = size.width * 0.16;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    final r = rect.deflate(stroke / 2);
    if (total <= 0) {
      canvas.drawArc(r, 0, math.pi * 2, false, paint..color = AppColors.border);
      return;
    }
    var start = -math.pi / 2;
    for (final (v, c) in slices) {
      final sweep = v / total * math.pi * 2;
      canvas.drawArc(
        r,
        start,
        math.max(0, sweep - 0.02),
        false,
        paint..color = c,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) =>
      old.slices != slices || old.total != total;
}
