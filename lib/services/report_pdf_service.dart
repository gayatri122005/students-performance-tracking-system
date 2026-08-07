import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/report_snapshot.dart';
import 'report_chart_renderer.dart';
import 'report_file_saver.dart';

class GeneratedReportFile {
  final Uint8List bytes;
  final String fileName;
  final String? savedPath;

  const GeneratedReportFile({
    required this.bytes,
    required this.fileName,
    required this.savedPath,
  });
}

class ReportPdfService {
  static Future<GeneratedReportFile> generateAndSave(
    ReportSnapshot snapshot,
  ) async {
    final assessmentChart =
        await ReportChartRenderer.renderAssessmentTrendBarChart(
          snapshot.dashboardData.assessmentTrend,
        );
    final semesterChart = await ReportChartRenderer.renderSemesterBarChart(
      snapshot.dashboardData.semesterTrend,
      highlightedSemester: snapshot.focusedSemester?.semester,
    );
    final growthChart = await ReportChartRenderer.renderGrowthChart(
      snapshot.dashboardData.semesterTrend,
    );

    final pdf = pw.Document(
      title: 'Academic Report - ${snapshot.userName}',
      author: 'SPT',
      subject: 'Academic performance report',
    );
    final generatedOn = _formatDateTime(snapshot.generatedAt);

    pdf.addPage(
      pw.MultiPage(
        pageTheme: pw.PageTheme(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.fromLTRB(28, 28, 28, 32),
        ),
        build: (context) {
          return [
            _header(snapshot, generatedOn),
            pw.SizedBox(height: 16),
            _sectionTitle('User & Academic Details'),
            _detailsGrid(snapshot),
            pw.SizedBox(height: 16),
            _sectionTitle('Performance Summary'),
            _summaryGrid(snapshot),
            pw.SizedBox(height: 16),
            _sectionTitle('Charts & Visualizations'),
            _chartCard(
              title: 'Assessment Trends',
              subtitle: 'Individual assessment scores shown as a bar chart',
              bytes: assessmentChart,
            ),
            pw.SizedBox(height: 12),
            _chartCard(
              title: 'Semester-wise Performance',
              subtitle: 'Semester score comparison for the active class',
              bytes: semesterChart,
            ),
            pw.SizedBox(height: 12),
            _chartCard(
              title: 'Growth Graph',
              subtitle:
                  'Overall growth trend across semesters (${snapshot.growthLabel})',
              bytes: growthChart,
            ),
            pw.SizedBox(height: 16),
            _sectionTitle('Subject-wise Analysis'),
            _analysisSection(snapshot),
            pw.SizedBox(height: 16),
            _sectionTitle('Suggestions & Recommendations'),
            _suggestionsSection(snapshot),
            pw.SizedBox(height: 16),
            _sectionTitle('Semester Summary'),
            _semesterSummaryTable(snapshot),
          ];
        },
      ),
    );

    final bytes = await pdf.save();
    final fileName = _buildFileName(snapshot);
    final savedPath = await savePdfFile(bytes, fileName);
    return GeneratedReportFile(
      bytes: bytes,
      fileName: fileName,
      savedPath: savedPath,
    );
  }

  static Future<void> share(GeneratedReportFile file) {
    return Printing.sharePdf(bytes: file.bytes, filename: file.fileName);
  }

  static pw.Widget _header(ReportSnapshot snapshot, String generatedOn) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(20),
      decoration: pw.BoxDecoration(
        color: PdfColor.fromInt(0xFFF3F7FF),
        borderRadius: pw.BorderRadius.circular(18),
        border: pw.Border.all(color: PdfColor.fromInt(0xFFDCE6F7)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            'Academic Performance Report',
            style: pw.TextStyle(
              fontSize: 22,
              fontWeight: pw.FontWeight.bold,
              color: PdfColor.fromInt(0xFF14376B),
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Text(
            '${snapshot.userName} | ${snapshot.classLevel} | ${snapshot.selectedSemesterLabel}',
            style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey700),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            'Generated on $generatedOn',
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600),
          ),
        ],
      ),
    );
  }

  static pw.Widget _sectionTitle(String title) {
    return pw.Text(
      title,
      style: pw.TextStyle(
        fontSize: 15,
        fontWeight: pw.FontWeight.bold,
        color: PdfColor.fromInt(0xFF1D2B45),
      ),
    );
  }

  static pw.Widget _detailsGrid(ReportSnapshot snapshot) {
    return pw.Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        _detailTile('Name', snapshot.userName),
        _detailTile(
          'Course',
          '${snapshot.courseCode} | ${snapshot.courseLabel}',
        ),
        _detailTile(
          'Current Class',
          '${snapshot.classLevel} | ${snapshot.classLabel}',
        ),
        _detailTile('Selected Semester', snapshot.selectedSemesterLabel),
      ],
    );
  }

  static pw.Widget _summaryGrid(ReportSnapshot snapshot) {
    return pw.Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        _summaryTile(
          'Overall Score',
          '${snapshot.overallScore.toStringAsFixed(1)}%',
        ),
        _summaryTile(
          'Class Test Prediction',
          snapshot.classTestPrediction.hasData
              ? '${snapshot.classTestPrediction.value.toStringAsFixed(1)}%'
              : 'Pending',
        ),
        _summaryTile(
          'Final Marks Prediction',
          snapshot.finalMarksPrediction.hasData
              ? '${snapshot.finalMarksPrediction.value.toStringAsFixed(1)}%'
              : 'Pending',
        ),
        _summaryTile(
          'Estimated GPA',
          snapshot.finalMarksPrediction.hasData
              ? snapshot.finalMarksPrediction.estimatedGpa.toStringAsFixed(2)
              : '--',
        ),
        _summaryTile('Growth Status', snapshot.growthLabel),
      ],
    );
  }

  static pw.Widget _analysisSection(ReportSnapshot snapshot) {
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(
          child: _analysisCard(
            'Strong Subjects',
            snapshot.dashboardData.areaAnalysis.strongAreas,
            PdfColor.fromInt(0xFF197A3E),
          ),
        ),
        pw.SizedBox(width: 10),
        pw.Expanded(
          child: _analysisCard(
            'Weak Subjects',
            snapshot.dashboardData.areaAnalysis.weakAreas,
            PdfColor.fromInt(0xFFC54337),
          ),
        ),
      ],
    );
  }

  static pw.Widget _suggestionsSection(ReportSnapshot snapshot) {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(14),
      decoration: pw.BoxDecoration(
        color: PdfColor.fromInt(0xFFF9FBFE),
        borderRadius: pw.BorderRadius.circular(14),
        border: pw.Border.all(color: PdfColor.fromInt(0xFFE1E9F5)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: snapshot.suggestions
            .map(
              (suggestion) => pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 8),
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      '- ',
                      style: pw.TextStyle(
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColor.fromInt(0xFF1F5FE5),
                      ),
                    ),
                    pw.Expanded(
                      child: pw.Text(
                        suggestion,
                        style: const pw.TextStyle(
                          fontSize: 11,
                          color: PdfColors.grey800,
                          lineSpacing: 2,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  static pw.Widget _semesterSummaryTable(ReportSnapshot snapshot) {
    return pw.TableHelper.fromTextArray(
      headerDecoration: pw.BoxDecoration(color: PdfColor.fromInt(0xFFEFF5FF)),
      headerStyle: pw.TextStyle(
        fontWeight: pw.FontWeight.bold,
        color: PdfColor.fromInt(0xFF19335C),
        fontSize: 10,
      ),
      cellStyle: const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey900),
      cellAlignments: const {
        0: pw.Alignment.centerLeft,
        1: pw.Alignment.centerLeft,
        2: pw.Alignment.centerRight,
        3: pw.Alignment.centerRight,
        4: pw.Alignment.centerRight,
        5: pw.Alignment.centerLeft,
        6: pw.Alignment.centerLeft,
      },
      columnWidths: {
        0: const pw.FixedColumnWidth(48),
        1: const pw.FixedColumnWidth(54),
        2: const pw.FixedColumnWidth(68),
        3: const pw.FixedColumnWidth(52),
        4: const pw.FixedColumnWidth(66),
        5: const pw.FixedColumnWidth(118),
        6: const pw.FlexColumnWidth(),
      },
      headers: const [
        'Class',
        'Semester',
        'Predicted %',
        'GPA',
        'CT Pred.',
        'Assessments',
        'Improvement Suggestion',
      ],
      data: snapshot.dashboardData.semesterSummaryRows.map((row) {
        return [
          row.classLevel,
          'Sem ${row.semester}',
          row.hasData ? row.predictedPercentage.toStringAsFixed(1) : 'Pending',
          row.hasData ? row.estimatedGpa.toStringAsFixed(2) : '-',
          row.hasData && row.classTestPredictionScore > 0
              ? row.classTestPredictionScore.toStringAsFixed(1)
              : '-',
          row.assessmentScores.isEmpty
              ? 'No scores'
              : row.assessmentScores
                    .map((score) => score.toStringAsFixed(0))
                    .join(', '),
          row.improvementSuggestion,
        ];
      }).toList(),
    );
  }

  static pw.Widget _chartCard({
    required String title,
    required String subtitle,
    required Uint8List bytes,
  }) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        borderRadius: pw.BorderRadius.circular(14),
        border: pw.Border.all(color: PdfColor.fromInt(0xFFE1E9F5)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            title,
            style: pw.TextStyle(
              fontSize: 12,
              fontWeight: pw.FontWeight.bold,
              color: PdfColor.fromInt(0xFF1D2B45),
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            subtitle,
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
          ),
          pw.SizedBox(height: 10),
          pw.Image(pw.MemoryImage(bytes), height: 180, fit: pw.BoxFit.contain),
        ],
      ),
    );
  }

  static pw.Widget _detailTile(String title, String value) {
    return pw.Container(
      width: 245,
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        borderRadius: pw.BorderRadius.circular(14),
        border: pw.Border.all(color: PdfColor.fromInt(0xFFE1E9F5)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            title,
            style: pw.TextStyle(
              fontSize: 10,
              fontWeight: pw.FontWeight.bold,
              color: PdfColor.fromInt(0xFF4E6485),
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            value,
            style: pw.TextStyle(
              fontSize: 11,
              fontWeight: pw.FontWeight.bold,
              color: PdfColor.fromInt(0xFF1D2B45),
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _summaryTile(String title, String value) {
    return pw.Container(
      width: 160,
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        color: PdfColor.fromInt(0xFFF9FBFE),
        borderRadius: pw.BorderRadius.circular(14),
        border: pw.Border.all(color: PdfColor.fromInt(0xFFE1E9F5)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            title,
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
          ),
          pw.SizedBox(height: 5),
          pw.Text(
            value,
            style: pw.TextStyle(
              fontSize: 14,
              fontWeight: pw.FontWeight.bold,
              color: PdfColor.fromInt(0xFF163A77),
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _analysisCard(
    String title,
    List<String> items,
    PdfColor color,
  ) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        borderRadius: pw.BorderRadius.circular(14),
        border: pw.Border.all(color: PdfColor.fromInt(0xFFE1E9F5)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            title,
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: color),
          ),
          pw.SizedBox(height: 8),
          if (items.isEmpty)
            pw.Text(
              'No data available yet.',
              style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600),
            )
          else
            ...items
                .take(6)
                .map(
                  (item) => pw.Padding(
                    padding: const pw.EdgeInsets.only(bottom: 6),
                    child: pw.Text(
                      item,
                      style: const pw.TextStyle(fontSize: 10.5),
                    ),
                  ),
                ),
        ],
      ),
    );
  }

  static String _buildFileName(ReportSnapshot snapshot) {
    final classPart = snapshot.classLevel.toLowerCase();
    final semesterPart = snapshot.selectedSemester == null
        ? 'all'
        : 'sem${snapshot.selectedSemester}';
    final date = snapshot.generatedAt.toIso8601String().split('T').first;
    return 'academic_report_${classPart}_${semesterPart}_$date.pdf';
  }

  static String _formatDateTime(DateTime value) {
    final local = value.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$day/$month/${local.year} $hour:$minute';
  }
}
