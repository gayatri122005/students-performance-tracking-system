import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/app_ui.dart';
import 'performance_analytics_service.dart';

const _reportExportLeftPadding = 92.0;
const _reportExportRightPadding = 42.0;

class ReportChartRenderer {
  static Future<Uint8List> renderAssessmentTrendBarChart(
    List<AssessmentTrendPoint> points, {
    int width = 1200,
    int height = 520,
  }) {
    return _renderChart(
      width: width,
      height: height,
      painter: (canvas, size) => _paintAssessmentBars(canvas, size, points),
    );
  }

  static Future<Uint8List> renderSemesterBarChart(
    List<SemesterPerformancePoint> points, {
    int? highlightedSemester,
    int width = 1200,
    int height = 520,
  }) {
    return _renderChart(
      width: width,
      height: height,
      painter: (canvas, size) => _paintSemesterBars(
        canvas,
        size,
        points,
        highlightedSemester: highlightedSemester,
      ),
    );
  }

  static Future<Uint8List> renderGrowthChart(
    List<SemesterPerformancePoint> points, {
    int width = 1200,
    int height = 520,
  }) {
    return _renderChart(
      width: width,
      height: height,
      painter: (canvas, size) => _paintGrowthChart(canvas, size, points),
    );
  }

  static Future<Uint8List> _renderChart({
    required int width,
    required int height,
    required void Function(Canvas canvas, Size size) painter,
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final size = Size(width.toDouble(), height.toDouble());

    final backgroundRect = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(28),
    );
    canvas.drawRRect(backgroundRect, Paint()..color = Colors.white);
    canvas.drawRRect(
      backgroundRect,
      Paint()
        ..color = AppUiColors.border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    painter(canvas, size);

    final image = await recorder.endRecording().toImage(width, height);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    return byteData!.buffer.asUint8List();
  }

  static void _paintAssessmentBars(
    Canvas canvas,
    Size size,
    List<AssessmentTrendPoint> points,
  ) {
    const left = _reportExportLeftPadding;
    const bottom = 84.0;
    const top = 40.0;
    const right = _reportExportRightPadding;
    _paintAxes(
      canvas,
      size,
      left: left,
      top: top,
      right: right,
      bottom: bottom,
    );

    if (points.isEmpty) {
      _paintEmptyState(canvas, size, 'No assessment trend data available');
      return;
    }

    final chartWidth = size.width - left - right;
    final chartHeight = size.height - top - bottom;
    _paintText(
      canvas,
      'Score (%)',
      const Offset(26, 12),
      color: AppUiColors.body,
      fontSize: 20,
      fontWeight: FontWeight.w700,
    );
    for (var step = 0; step <= 4; step++) {
      final value = 100 - (step * 25);
      final y = top + (chartHeight * (step / 4));
      canvas.drawLine(
        Offset(left, y),
        Offset(size.width - right, y),
        Paint()
          ..color = const Color(0xFFE9EEF6)
          ..strokeWidth = 1,
      );
      _paintText(
        canvas,
        '${value.round()}',
        Offset(18, y - 10),
        color: AppUiColors.body,
        fontSize: 18,
      );
    }

    final slotWidth = chartWidth / points.length;
    final barWidth = math.min(72.0, slotWidth * 0.5);
    final labelStep = points.length <= 5 || slotWidth >= 120 ? 1 : 2;
    for (var i = 0; i < points.length; i++) {
      final point = points[i];
      final x = left + (slotWidth * i) + (slotWidth / 2);
      final barHeight = chartHeight * (point.score.clamp(0, 100) / 100);
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          x - (barWidth / 2),
          size.height - bottom - barHeight,
          barWidth,
          barHeight,
        ),
        const Radius.circular(18),
      );
      canvas.drawRRect(rect, Paint()..color = const Color(0xFF2B67E8));
      canvas.drawLine(
        Offset(x, size.height - bottom),
        Offset(x, size.height - bottom + 8),
        Paint()
          ..color = const Color(0xFFD3DDEA)
          ..strokeWidth = 2,
      );
      _paintText(
        canvas,
        '${point.score.toStringAsFixed(0)}%',
        Offset(x - 22, size.height - bottom - barHeight - 30),
        color: AppUiColors.title,
        fontSize: 18,
        fontWeight: FontWeight.w700,
      );
      if (i % labelStep == 0) {
        _paintText(
          canvas,
          point.label,
          Offset(x - 20, size.height - bottom + 18),
          color: AppUiColors.body,
          fontSize: 18,
        );
      }
    }
    _paintText(
      canvas,
      'Assessments',
      Offset((size.width / 2) - 62, size.height - 42),
      color: AppUiColors.body,
      fontSize: 20,
      fontWeight: FontWeight.w700,
    );
  }

  static void _paintSemesterBars(
    Canvas canvas,
    Size size,
    List<SemesterPerformancePoint> points, {
    int? highlightedSemester,
  }) {
    const left = _reportExportLeftPadding;
    const bottom = 84.0;
    const top = 40.0;
    const right = _reportExportRightPadding;
    _paintAxes(
      canvas,
      size,
      left: left,
      top: top,
      right: right,
      bottom: bottom,
    );

    if (points.isEmpty) {
      _paintEmptyState(canvas, size, 'No semester performance data available');
      return;
    }

    final chartWidth = size.width - left - right;
    final chartHeight = size.height - top - bottom;
    _paintText(
      canvas,
      'Score (%)',
      const Offset(26, 12),
      color: AppUiColors.body,
      fontSize: 20,
      fontWeight: FontWeight.w700,
    );
    final slotWidth = chartWidth / points.length;
    final barWidth = math.min(72.0, slotWidth * 0.5);
    final labelStep = points.length <= 5 || slotWidth >= 120 ? 1 : 2;

    for (var step = 0; step <= 4; step++) {
      final y = top + (chartHeight * (step / 4));
      final value = 100 - (step * 25);
      canvas.drawLine(
        Offset(left, y),
        Offset(size.width - right, y),
        Paint()
          ..color = const Color(0xFFE9EEF6)
          ..strokeWidth = 1,
      );
      _paintText(
        canvas,
        '$value',
        Offset(18, y - 10),
        color: AppUiColors.body,
        fontSize: 18,
      );
    }

    for (var i = 0; i < points.length; i++) {
      final point = points[i];
      final x = left + (slotWidth * i) + (slotWidth / 2);
      final barHeight = chartHeight * (point.averageScore.clamp(0, 100) / 100);
      final color = point.hasData
          ? (point.semester == highlightedSemester
                ? const Color(0xFF0F8B8D)
                : AppUiColors.primaryBlue)
          : const Color(0xFFD5DFEE);
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          x - (barWidth / 2),
          size.height - bottom - barHeight,
          barWidth,
          barHeight,
        ),
        const Radius.circular(18),
      );
      canvas.drawRRect(rect, Paint()..color = color);
      canvas.drawLine(
        Offset(x, size.height - bottom),
        Offset(x, size.height - bottom + 8),
        Paint()
          ..color = const Color(0xFFD3DDEA)
          ..strokeWidth = 2,
      );
      if (i % labelStep == 0 || point.semester == highlightedSemester) {
        _paintText(
          canvas,
          point.label,
          Offset(x - 24, size.height - bottom + 18),
          color: AppUiColors.body,
          fontSize: 18,
        );
      }
      if (point.hasData) {
        _paintText(
          canvas,
          '${point.averageScore.toStringAsFixed(0)}%',
          Offset(x - 22, size.height - bottom - barHeight - 30),
          color: AppUiColors.title,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        );
      }
    }
    _paintText(
      canvas,
      'Semesters',
      Offset((size.width / 2) - 52, size.height - 42),
      color: AppUiColors.body,
      fontSize: 20,
      fontWeight: FontWeight.w700,
    );
  }

  static void _paintGrowthChart(
    Canvas canvas,
    Size size,
    List<SemesterPerformancePoint> points,
  ) {
    final usablePoints = points.where((point) => point.hasData).toList();
    _paintGrowthLine(
      canvas,
      size,
      usablePoints
          .map(
            (point) => AssessmentTrendPoint(
              id: point.semesterId,
              label: point.label,
              score: point.averageScore,
              timestamp: point.timestamp ?? DateTime.now(),
              performanceLevel: point.predictionResult,
            ),
          )
          .toList(),
    );
  }

  static void _paintGrowthLine(
    Canvas canvas,
    Size size,
    List<AssessmentTrendPoint> points,
  ) {
    const left = _reportExportLeftPadding;
    const bottom = 84.0;
    const top = 40.0;
    const right = _reportExportRightPadding;
    _paintAxes(
      canvas,
      size,
      left: left,
      top: top,
      right: right,
      bottom: bottom,
    );

    if (points.isEmpty) {
      _paintEmptyState(canvas, size, 'No growth trend data available');
      return;
    }

    final chartWidth = size.width - left - right;
    final chartHeight = size.height - top - bottom;
    _paintText(
      canvas,
      'Score (%)',
      const Offset(26, 12),
      color: AppUiColors.body,
      fontSize: 20,
      fontWeight: FontWeight.w700,
    );
    final minValue = points.map((point) => point.score).reduce(math.min);
    final maxValue = points.map((point) => point.score).reduce(math.max);
    final range = math.max(10.0, (maxValue - minValue).abs());
    final offsets = <Offset>[];
    final labelStep = points.length <= 5 || chartWidth / points.length >= 120
        ? 1
        : 2;

    for (var i = 0; i < points.length; i++) {
      final denominator = points.length == 1 ? 1 : points.length - 1;
      final x = left + (i / denominator) * chartWidth;
      final normalized = (points[i].score - minValue) / range;
      final y = size.height - bottom - (normalized * chartHeight);
      offsets.add(Offset(x, y));
    }

    for (var step = 0; step <= 4; step++) {
      final value = maxValue - ((maxValue - minValue) * (step / 4));
      final y = top + (chartHeight * (step / 4));
      canvas.drawLine(
        Offset(left, y),
        Offset(size.width - right, y),
        Paint()
          ..color = const Color(0xFFE9EEF6)
          ..strokeWidth = 1,
      );
      _paintText(
        canvas,
        '${value.round()}',
        Offset(18, y - 10),
        color: AppUiColors.body,
        fontSize: 18,
      );
    }

    if (offsets.length > 1) {
      final linePath = Path()..moveTo(offsets.first.dx, offsets.first.dy);
      for (var i = 0; i < offsets.length - 1; i++) {
        final current = offsets[i];
        final next = offsets[i + 1];
        final controlX = (current.dx + next.dx) / 2;
        linePath.quadraticBezierTo(controlX, current.dy, next.dx, next.dy);
      }
      canvas.drawPath(
        linePath,
        Paint()
          ..color = const Color(0xFF2B67E8)
          ..strokeWidth = 6
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    for (var i = 0; i < offsets.length; i++) {
      canvas.drawLine(
        Offset(offsets[i].dx, size.height - bottom),
        Offset(offsets[i].dx, size.height - bottom + 8),
        Paint()
          ..color = const Color(0xFFD3DDEA)
          ..strokeWidth = 2,
      );
      canvas.drawCircle(
        offsets[i],
        8,
        Paint()..color = const Color(0xFF0F8B8D),
      );
      canvas.drawCircle(offsets[i], 4, Paint()..color = Colors.white);
      _paintText(
        canvas,
        '${points[i].score.toStringAsFixed(0)}%',
        Offset(offsets[i].dx - 22, offsets[i].dy - 36),
        color: AppUiColors.title,
        fontSize: 18,
        fontWeight: FontWeight.w700,
      );
      if (i % labelStep == 0 || i == offsets.length - 1) {
        _paintText(
          canvas,
          points[i].label,
          Offset(offsets[i].dx - 18, size.height - bottom + 18),
          color: AppUiColors.body,
          fontSize: 18,
        );
      }
    }
    _paintText(
      canvas,
      'Semesters',
      Offset((size.width / 2) - 52, size.height - 42),
      color: AppUiColors.body,
      fontSize: 20,
      fontWeight: FontWeight.w700,
    );
  }

  static void _paintAxes(
    Canvas canvas,
    Size size, {
    required double left,
    required double top,
    required double right,
    required double bottom,
  }) {
    final axisPaint = Paint()
      ..color = const Color(0xFFD3DDEA)
      ..strokeWidth = 2;
    canvas.drawLine(
      Offset(left, top),
      Offset(left, size.height - bottom),
      axisPaint,
    );
    canvas.drawLine(
      Offset(left, size.height - bottom),
      Offset(size.width - right, size.height - bottom),
      axisPaint,
    );
  }

  static void _paintEmptyState(Canvas canvas, Size size, String message) {
    _paintText(
      canvas,
      message,
      Offset(size.width / 2 - 190, size.height / 2 - 14),
      color: AppUiColors.body,
      fontSize: 24,
      fontWeight: FontWeight.w600,
    );
  }

  static void _paintText(
    Canvas canvas,
    String text,
    Offset offset, {
    required Color color,
    required double fontSize,
    FontWeight fontWeight = FontWeight.w500,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: fontWeight,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, offset);
  }
}
