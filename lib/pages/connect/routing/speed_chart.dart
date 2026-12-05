import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:onexray/core/tools/traffic_format.dart';
import 'package:onexray/pages/connect/routing/monitor_l10n.dart';
import 'package:onexray/pages/theme/color.dart';
import 'package:onexray/pages/theme/font.dart';
import 'package:onexray/pages/theme/layout.dart';

class SpeedSamplePoint {
  final int proxySpeed;
  final int directSpeed;
  final int netbirdSpeed;

  const SpeedSamplePoint({
    required this.proxySpeed,
    required this.directSpeed,
    required this.netbirdSpeed,
  });

  int get maxSeries =>
      math.max(proxySpeed, math.max(directSpeed, netbirdSpeed));
}

class RoutingSpeedChart extends StatelessWidget {
  const RoutingSpeedChart({
    super.key,
    required this.samples,
    this.showNetBird = false,
    this.height = 96,
  });

  final List<SpeedSamplePoint> samples;
  final bool showNetBird;
  final double height;

  @override
  Widget build(BuildContext context) {
    final palette = ColorManager.palette(context);
    final ml = RoutingMonitorL10n.of(context);
    var maxRate = 1024;
    for (final s in samples) {
      if (s.maxSeries > maxRate) maxRate = s.maxSeries;
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: palette.secondary.withValues(alpha: .55),
        borderRadius: BorderRadius.circular(AppRadii.control),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  ml.speedHistoryTitle,
                  style: AppTypography.code.copyWith(
                    color: palette.mutedForeground,
                  ),
                ),
              ),
              _LegendItem(color: palette.chart1, label: ml.catProxy),
              const SizedBox(width: 10),
              _LegendItem(color: palette.chart2, label: ml.catDirect),
              if (showNetBird) ...[
                const SizedBox(width: 10),
                _LegendItem(color: palette.chart5, label: ml.catNetBird),
              ],
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: height,
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _SpeedChartPainter(
                      samples: samples,
                      maxRate: maxRate,
                      showNetBird: showNetBird,
                      proxyColor: palette.chart1,
                      directColor: palette.chart2,
                      netbirdColor: palette.chart5,
                      gridColor: palette.border,
                    ),
                  ),
                ),
                PositionedDirectional(
                  top: 0,
                  end: 0,
                  child: Text(
                    '${formatTraffic(maxRate, connection: true)}/s',
                    textDirection: TextDirection.ltr,
                    style: AppTypography.code.copyWith(
                      fontSize: 10,
                      color: palette.mutedForeground,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = ColorManager.palette(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: AppTypography.code.copyWith(color: palette.mutedStrong),
        ),
      ],
    );
  }
}

class _SpeedChartPainter extends CustomPainter {
  final List<SpeedSamplePoint> samples;
  final int maxRate;
  final bool showNetBird;
  final Color proxyColor;
  final Color directColor;
  final Color netbirdColor;
  final Color gridColor;

  const _SpeedChartPainter({
    required this.samples,
    required this.maxRate,
    required this.showNetBird,
    required this.proxyColor,
    required this.directColor,
    required this.netbirdColor,
    required this.gridColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (final ratio in const [0.0, 0.5, 1.0]) {
      final y = size.height * ratio;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    if (samples.isEmpty) return;

    if (showNetBird) {
      _drawSeries(
        canvas,
        size,
        [for (final s in samples) s.netbirdSpeed],
        netbirdColor,
      );
    }
    _drawSeries(
      canvas,
      size,
      [for (final s in samples) s.directSpeed],
      directColor,
    );
    _drawSeries(
      canvas,
      size,
      [for (final s in samples) s.proxySpeed],
      proxyColor,
    );
  }

  void _drawSeries(Canvas canvas, Size size, List<int> values, Color color) {
    if (values.isEmpty) return;
    final count = values.length;
    final maxY = math.max(1, maxRate).toDouble();
    final stepX = count > 1 ? size.width / (count - 1) : size.width;
    final linePath = Path();
    final fillPath = Path();

    for (var i = 0; i < count; i++) {
      final x = count == 1 ? size.width : i * stepX;
      final normalized = (values[i] / maxY).clamp(0.0, 1.0);
      final y = size.height - (normalized * (size.height - 6)) - 2;
      if (i == 0) {
        linePath.moveTo(x, y);
        fillPath.moveTo(x, size.height);
        fillPath.lineTo(x, y);
      } else {
        linePath.lineTo(x, y);
        fillPath.lineTo(x, y);
      }
      if (i == count - 1) {
        fillPath.lineTo(x, size.height);
        fillPath.close();
      }
    }

    if (count > 1) {
      final fillPaint = Paint()
        ..color = color.withValues(alpha: 0.14)
        ..style = PaintingStyle.fill;
      canvas.drawPath(fillPath, fillPaint);
    }

    final strokePaint = Paint()
      ..color = color
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(linePath, strokePaint);
  }

  @override
  bool shouldRepaint(covariant _SpeedChartPainter oldDelegate) =>
      oldDelegate.samples != samples ||
      oldDelegate.maxRate != maxRate ||
      oldDelegate.showNetBird != showNetBird;
}
