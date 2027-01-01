import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../services/analytics_data.dart';
import '../widgets/common.dart';

/// Emerald (collected) and coral (expenses / overdue) palette matching StayLedger.
const kEmeraldColor = Color(0xFF10B981);
const kCoralColor = Color(0xFFEF4444);
const kAmberColor = Color(0xFFF59E0B);

/// Grouped vertical bar chart comparing Rent Collected vs. Expenses per month,
/// with tap-to-inspect tooltip showing exact ₹ values and net profit/loss.
class IncomeExpenseBarChart extends StatelessWidget {
  final List<MonthlyBarPoint> points;
  final int? selectedIndex;
  final ValueChanged<int?> onSelectIndex;

  const IncomeExpenseBarChart({
    super.key,
    required this.points,
    required this.selectedIndex,
    required this.onSelectIndex,
  });

  @override
  Widget build(BuildContext context) {
    final maxVal = points.fold<double>(
      1000.0,
      (m, p) => math.max(m, math.max(p.collected, p.expenses)),
    );
    final activeIdx =
        (selectedIndex != null && selectedIndex! < points.length)
            ? selectedIndex
            : null;
    final activePoint = activeIdx == null ? null : points[activeIdx];
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final gridColor = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final labelColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Interactive tooltip banner
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          child: activePoint == null
              ? Container(
                  key: const ValueKey('hint'),
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: gridColor.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    'Tap any month bar to inspect exact ₹ values & net cash flow',
                    style: TextStyle(fontSize: 11.5, color: labelColor),
                  ),
                )
              : Container(
                  key: ValueKey('tip_${activePoint.monthKey}'),
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF1E293B)
                        : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: activePoint.net >= 0
                          ? kEmeraldColor.withValues(alpha: 0.45)
                          : kCoralColor.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        monthLabel(activePoint.monthKey),
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        'In: ${fmtMoney(activePoint.collected)}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: kEmeraldColor,
                        ),
                      ),
                      Text(
                        'Out: ${fmtMoney(activePoint.expenses)}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: kCoralColor,
                        ),
                      ),
                      Text(
                        'Net: ${activePoint.net >= 0 ? '+' : ''}${fmtMoney(activePoint.net)}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: activePoint.net >= 0
                              ? kEmeraldColor
                              : kCoralColor,
                        ),
                      ),
                    ],
                  ),
                ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            const height = 176.0;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (details) {
                if (points.isEmpty) return;
                const leftPad = 40.0;
                final plotW = math.max(1.0, width - leftPad);
                final dx = details.localPosition.dx - leftPad;
                if (dx < 0) return;
                final idx =
                    ((dx / plotW) * points.length).floor().clamp(0, points.length - 1);
                onSelectIndex(selectedIndex == idx ? null : idx);
              },
              child: CustomPaint(
                size: Size(width, height),
                painter: _GroupedBarChartPainter(
                  points: points,
                  maxVal: maxVal,
                  selectedIndex: activeIdx,
                  gridColor: gridColor,
                  labelColor: labelColor,
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _GroupedBarChartPainter extends CustomPainter {
  final List<MonthlyBarPoint> points;
  final double maxVal;
  final int? selectedIndex;
  final Color gridColor;
  final Color labelColor;

  _GroupedBarChartPainter({
    required this.points,
    required this.maxVal,
    required this.selectedIndex,
    required this.gridColor,
    required this.labelColor,
  });

  String _shortAmount(double v) {
    if (v >= 100000) return '₹${(v / 100000).toStringAsFixed(1)}L';
    if (v >= 1000) return '₹${(v / 1000).toStringAsFixed(0)}k';
    return '₹${v.toStringAsFixed(0)}';
  }

  @override
  void paint(Canvas canvas, Size size) {
    const leftPad = 42.0;
    const topPad = 10.0;
    const bottomPad = 24.0;
    final plotW = math.max(1.0, size.width - leftPad);
    final plotH = math.max(1.0, size.height - topPad - bottomPad);

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;

    // Draw 3 horizontal grid lines (0%, 50%, 100%)
    for (final frac in [0.0, 0.5, 1.0]) {
      final y = topPad + plotH * (1 - frac);
      canvas.drawLine(Offset(leftPad, y), Offset(size.width, y), gridPaint);
      final tp = TextPainter(
        text: TextSpan(
          text: _shortAmount(maxVal * frac),
          style: TextStyle(fontSize: 9.5, color: labelColor),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: leftPad - 4);
      tp.paint(canvas, Offset(leftPad - tp.width - 5, y - tp.height / 2));
    }

    if (points.isEmpty) return;

    final slotW = plotW / points.length;
    final barW = math.min(18.0, math.max(4.0, (slotW - 10) / 2.2));
    final gap = math.min(4.0, barW * 0.25);

    final barArea = Rect.fromLTWH(leftPad, topPad, plotW, plotH);
    final colPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF34D399), Color(0xFF059669)],
      ).createShader(barArea);
    final expPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFFB7185), Color(0xFFE11D48)],
      ).createShader(barArea);
    final hlPaint = Paint()..color = kEmeraldColor.withValues(alpha: 0.10);

    for (var i = 0; i < points.length; i++) {
      final p = points[i];
      final slotLeft = leftPad + i * slotW;
      final cx = slotLeft + slotW / 2;

      if (selectedIndex == i) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(slotLeft + 2, topPad, slotW - 4, plotH),
            const Radius.circular(6),
          ),
          hlPaint,
        );
      }

      final colH = (p.collected / maxVal).clamp(0.0, 1.0) * plotH;
      final expH = (p.expenses / maxVal).clamp(0.0, 1.0) * plotH;

      final colRect = RRect.fromRectAndCorners(
        Rect.fromLTWH(cx - barW - gap / 2, topPad + plotH - colH, barW, colH),
        topLeft: const Radius.circular(7),
        topRight: const Radius.circular(7),
      );
      final expRect = RRect.fromRectAndCorners(
        Rect.fromLTWH(cx + gap / 2, topPad + plotH - expH, barW, expH),
        topLeft: const Radius.circular(7),
        topRight: const Radius.circular(7),
      );

      canvas.drawRRect(colRect, colPaint);
      canvas.drawRRect(expRect, expPaint);

      final shortLbl = monthLabel(p.monthKey).split(' ').first;
      final tp = TextPainter(
        text: TextSpan(
          text: shortLbl,
          style: TextStyle(
            fontSize: points.length > 8 ? 9 : 10.5,
            fontWeight:
                selectedIndex == i ? FontWeight.w800 : FontWeight.w600,
            color: labelColor,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(cx - tp.width / 2, topPad + plotH + 6));
    }
  }

  @override
  bool shouldRepaint(covariant _GroupedBarChartPainter old) =>
      old.points != points ||
      old.maxVal != maxVal ||
      old.selectedIndex != selectedIndex ||
      old.gridColor != gridColor ||
      old.labelColor != labelColor;
}

/// Ring/Donut chart breaking down total billed amount into Collected, Pending,
/// and Overdue, with centered collection-rate percentage.
class CollectionDonutChart extends StatelessWidget {
  final double collected;
  final double pending;
  final double overdue;
  final double collectionRatePct;

  const CollectionDonutChart({
    super.key,
    required this.collected,
    required this.pending,
    required this.overdue,
    required this.collectionRatePct,
  });

  @override
  Widget build(BuildContext context) {
    final total = collected + pending + overdue;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final trackColor =
        isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);

    return Row(
      children: [
        SizedBox(
          width: 128,
          height: 128,
          child: CustomPaint(
            painter: _DonutChartPainter(
              collected: collected,
              pending: pending,
              overdue: overdue,
              trackColor: trackColor,
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${collectionRatePct.toStringAsFixed(0)}%',
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    'Collected',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: isDark
                          ? const Color(0xFF94A3B8)
                          : const Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _donutLegendRow('Collected', collected, total, kEmeraldColor),
              const SizedBox(height: 8),
              _donutLegendRow(
                  'Partial / Pending', pending, total, kAmberColor),
              const SizedBox(height: 8),
              _donutLegendRow('Overdue', overdue, total, kCoralColor),
              const Divider(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Total Billed',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  Text(
                    fmtMoney(total),
                    style: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _donutLegendRow(
      String label, double value, double total, Color color) {
    final pct = total <= 0 ? 0.0 : (value / total * 100);
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
        Text(
          '${fmtMoney(value)} (${pct.toStringAsFixed(0)}%)',
          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

class _DonutChartPainter extends CustomPainter {
  final double collected;
  final double pending;
  final double overdue;
  final Color trackColor;

  _DonutChartPainter({
    required this.collected,
    required this.pending,
    required this.overdue,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const strokeW = 16.0;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeW) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..color = trackColor;
    canvas.drawCircle(center, radius, trackPaint);

    final total = collected + pending + overdue;
    if (total <= 0) return;

    final segments = <(double value, Color color)>[
      (collected, kEmeraldColor),
      (pending, kAmberColor),
      (overdue, kCoralColor),
    ];

    var startAngle = -math.pi / 2;
    for (final seg in segments) {
      if (seg.$1 <= 0) continue;
      final sweep = (seg.$1 / total) * math.pi * 2;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeW
        ..strokeCap = StrokeCap.butt
        ..color = seg.$2;
      canvas.drawArc(rect, startAngle, sweep, false, paint);
      startAngle += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutChartPainter old) =>
      old.collected != collected ||
      old.pending != pending ||
      old.overdue != overdue ||
      old.trackColor != trackColor;
}

/// Segmented horizontal utilization bar painted with rounded outer corners.
class UtilizationSegment {
  final int count;
  final Color color;
  final String label;

  const UtilizationSegment({
    required this.count,
    required this.color,
    required this.label,
  });
}

class SegmentedUtilizationBar extends StatelessWidget {
  final List<UtilizationSegment> segments;
  final int total;
  final double height;

  const SegmentedUtilizationBar({
    super.key,
    required this.segments,
    required this.total,
    this.height = 14,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      width: double.infinity,
      height: height,
      child: CustomPaint(
        painter: _SegmentedBarPainter(
          segments: segments,
          total: total,
          trackColor:
              isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
      ),
    );
  }
}

class _SegmentedBarPainter extends CustomPainter {
  final List<UtilizationSegment> segments;
  final int total;
  final Color trackColor;

  _SegmentedBarPainter({
    required this.segments,
    required this.total,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final outer = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.height / 2),
    );
    canvas.save();
    canvas.clipRRect(outer);
    canvas.drawRect(Offset.zero & size, Paint()..color = trackColor);

    if (total > 0) {
      var x = 0.0;
      for (final seg in segments) {
        if (seg.count <= 0) continue;
        final w = (seg.count / total) * size.width;
        canvas.drawRect(
          Rect.fromLTWH(x, 0, w, size.height),
          Paint()..color = seg.color,
        );
        x += w;
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SegmentedBarPainter old) =>
      old.segments != segments ||
      old.total != total ||
      old.trackColor != trackColor;
}

/// Running total of collections and expenses across the months of one year.
class CumulativeLineChart extends StatelessWidget {
  final List<MonthTotal> months;

  const CumulativeLineChart({super.key, required this.months});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    var inTotal = 0.0;
    var outTotal = 0.0;
    final collected = <double>[];
    final expenses = <double>[];
    for (final m in months) {
      inTotal += m.collected;
      outTotal += m.expenses;
      collected.add(inTotal);
      expenses.add(outTotal);
    }
    return SizedBox(
      width: double.infinity,
      height: 170,
      child: CustomPaint(
        painter: _CumulativePainter(
          labels: [
            for (final m in months) monthLabel(m.monthKey).split(' ').first
          ],
          collected: collected,
          expenses: expenses,
          gridColor: scheme.outlineVariant.withValues(alpha: 0.5),
          labelColor: scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _CumulativePainter extends CustomPainter {
  final List<String> labels;
  final List<double> collected;
  final List<double> expenses;
  final Color gridColor;
  final Color labelColor;

  _CumulativePainter({
    required this.labels,
    required this.collected,
    required this.expenses,
    required this.gridColor,
    required this.labelColor,
  });

  String _short(double v) {
    if (v >= 100000) return '₹${(v / 100000).toStringAsFixed(1)}L';
    if (v >= 1000) return '₹${(v / 1000).toStringAsFixed(0)}k';
    return '₹${v.toStringAsFixed(0)}';
  }

  void _text(Canvas canvas, String text, Offset Function(Size) at) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(fontSize: 9.5, color: labelColor),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, at(Size(tp.width, tp.height)));
  }

  @override
  void paint(Canvas canvas, Size size) {
    const leftPad = 42.0;
    const rightPad = 12.0;
    const topPad = 10.0;
    const bottomPad = 20.0;
    final plotW = math.max(1.0, size.width - leftPad - rightPad);
    final plotH = math.max(1.0, size.height - topPad - bottomPad);
    final maxVal = [1000.0, ...collected, ...expenses].reduce(math.max);

    for (final frac in [0.0, 0.5, 1.0]) {
      final y = topPad + plotH * (1 - frac);
      canvas.drawLine(
        Offset(leftPad, y),
        Offset(leftPad + plotW, y),
        Paint()..color = gridColor,
      );
      _text(canvas, _short(maxVal * frac),
          (s) => Offset(leftPad - s.width - 5, y - s.height / 2));
    }
    if (labels.isEmpty) return;

    double xAt(int i) => labels.length == 1
        ? leftPad + plotW / 2
        : leftPad + plotW * i / (labels.length - 1);
    double yAt(double v) => topPad + plotH * (1 - v / maxVal);

    void series(List<double> values, Color color, bool fill) {
      final path = Path()..moveTo(xAt(0), yAt(values.first));
      for (var i = 1; i < values.length; i++) {
        path.lineTo(xAt(i), yAt(values[i]));
      }
      if (fill && values.length > 1) {
        final area = Path.from(path)
          ..lineTo(xAt(values.length - 1), topPad + plotH)
          ..lineTo(xAt(0), topPad + plotH)
          ..close();
        canvas.drawPath(
          area,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                color.withValues(alpha: 0.3),
                color.withValues(alpha: 0.0),
              ],
            ).createShader(Rect.fromLTWH(leftPad, topPad, plotW, plotH)),
        );
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeJoin = StrokeJoin.round
          ..color = color,
      );
      canvas.drawCircle(
        Offset(xAt(values.length - 1), yAt(values.last)),
        4,
        Paint()..color = color,
      );
    }

    series(collected, kEmeraldColor, true);
    series(expenses, kCoralColor, false);

    final step = labels.length > 8 ? 2 : 1;
    for (var i = 0; i < labels.length; i += step) {
      _text(canvas, labels[i],
          (s) => Offset(xAt(i) - s.width / 2, topPad + plotH + 5));
    }
  }

  @override
  bool shouldRepaint(covariant _CumulativePainter old) => true;
}

/// One bar per month: green above the zero line for profit, red below for loss.
class NetProfitBarChart extends StatelessWidget {
  final List<MonthTotal> months;

  const NetProfitBarChart({super.key, required this.months});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 190,
      child: CustomPaint(
        painter: _NetProfitPainter(
          months: months,
          labelColor: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _NetProfitPainter extends CustomPainter {
  final List<MonthTotal> months;
  final Color labelColor;

  _NetProfitPainter({required this.months, required this.labelColor});

  void _text(Canvas canvas, String text, Offset Function(Size) at) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(fontSize: 9.5, color: labelColor),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, at(Size(tp.width, tp.height)));
  }

  String _short(double v) {
    final sign = v < 0 ? '-' : '';
    final a = v.abs();
    if (a >= 100000) return '$sign₹${(a / 100000).toStringAsFixed(1)}L';
    if (a >= 1000) return '$sign₹${(a / 1000).toStringAsFixed(0)}k';
    return '$sign₹${a.toStringAsFixed(0)}';
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (months.isEmpty) return;
    const leftPad = 44.0;
    const topPad = 8.0;
    const bottomPad = 20.0;
    final plotW = math.max(1.0, size.width - leftPad);
    final plotH = math.max(1.0, size.height - topPad - bottomPad);
    final high = months.fold<double>(0, (m, e) => math.max(m, e.net));
    final low = months.fold<double>(0, (m, e) => math.min(m, e.net));
    final span = math.max(1.0, high - low);
    double yAt(double v) => topPad + plotH * (high - v) / span;
    final zero = yAt(0);

    for (final v in {high, 0.0, low}) {
      canvas.drawLine(
        Offset(leftPad, yAt(v)),
        Offset(size.width, yAt(v)),
        Paint()..color = labelColor.withValues(alpha: 0.25),
      );
      _text(canvas, _short(v),
          (s) => Offset(leftPad - s.width - 5, yAt(v) - s.height / 2));
    }

    final slot = plotW / months.length;
    final barW = math.max(1.0, math.min(22.0, slot * 0.6));
    final step = math.max(1, (months.length / 6).ceil());
    for (var i = 0; i < months.length; i++) {
      final cx = leftPad + slot * i + slot / 2;
      final net = months[i].net;
      if (net != 0) {
        final y = yAt(net);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTRB(cx - barW / 2, math.min(y, zero), cx + barW / 2,
                math.max(y, zero)),
            const Radius.circular(5),
          ),
          Paint()..color = net > 0 ? kEmeraldColor : kCoralColor,
        );
      }
      if (i % step == 0) {
        _text(canvas, monthLabel(months[i].monthKey).split(' ').first,
            (s) => Offset(cx - s.width / 2, topPad + plotH + 5));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _NetProfitPainter old) => true;
}
