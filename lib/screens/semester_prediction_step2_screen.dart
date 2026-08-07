import 'dart:async';

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/academic_catalog.dart';
import '../models/semester_prediction_model.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../services/network_guard_service.dart';
import '../services/semester_prediction_service.dart';
import '../theme/app_ui.dart';
import 'semester_prediction_overview_screen.dart';

class SemesterPredictionStep2ActualScreen extends StatefulWidget {
  final SemesterPrediction prediction;

  const SemesterPredictionStep2ActualScreen({
    super.key,
    required this.prediction,
  });

  @override
  State<SemesterPredictionStep2ActualScreen> createState() =>
      _SemesterPredictionStep2ActualScreenState();
}

class _SemesterPredictionStep2ActualScreenState
    extends State<SemesterPredictionStep2ActualScreen> {
  static const Duration _requestTimeout = Duration(seconds: 10);
  static const String _saveRetryMessage =
      'Unable to save prediction. Please try again.';

  bool _saving = false;
  late Map<String, TextEditingController> _obtainedCtrls;
  late Map<String, TextEditingController> _totalCtrls;
  Map<String, String> _subjectRisk = {};

  @override
  void initState() {
    super.initState();
    final subjects = widget.prediction.selectedSubjects;
    _obtainedCtrls = {for (final s in subjects) s: TextEditingController()};
    _totalCtrls = {
      for (final s in subjects) s: TextEditingController(text: '100'),
    };
  }

  @override
  void dispose() {
    for (final controller in _obtainedCtrls.values) {
      controller.dispose();
    }
    for (final controller in _totalCtrls.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _recomputeRiskPreview() {
    final percentages = _toPercentagesOrNull();
    if (!mounted) return;
    setState(() {
      _subjectRisk = percentages == null
          ? <String, String>{}
          : SemesterPredictionService.analyzeSubjectRisk(percentages);
    });
  }

  Future<void> _showMessageDialog(String title, String message) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<bool> _showRetryDialog(String message) async {
    if (!mounted) return false;
    final shouldRetry = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Unable to Save Prediction'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Retry'),
          ),
        ],
      ),
    );
    return shouldRetry ?? false;
  }

  Map<String, double>? _toPercentagesOrNull() {
    final out = <String, double>{};
    for (final subject in widget.prediction.selectedSubjects) {
      final obtainedRaw = _obtainedCtrls[subject]!.text.trim();
      final totalRaw = _totalCtrls[subject]!.text.trim();
      if (obtainedRaw.isEmpty || totalRaw.isEmpty) {
        return null;
      }
      final obtained = double.tryParse(obtainedRaw);
      final total = double.tryParse(totalRaw);
      if (obtained == null || total == null || total <= 0 || obtained < 0) {
        return null;
      }
      if (obtained > total) {
        return null;
      }
      out[subject] = (obtained / total) * 100;
    }
    return out;
  }

  Future<void> _submitStep2() async {
    if (_saving) {
      return;
    }

    if (widget.prediction.selectedSubjects.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No subjects are selected for this semester yet.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final analyzedMarks = _toPercentagesOrNull();
    if (analyzedMarks == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Enter valid obtained and total marks for all selected subjects.',
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final analyzedRisk = SemesterPredictionService.analyzeSubjectRisk(
      analyzedMarks,
    );
    final overallRiskLevel = SemesterPredictionService.getOverallRiskLevel(
      analyzedMarks,
    );
    final gpaEstimate = SemesterPredictionService.estimateGPA(analyzedMarks);
    final suggestions = SemesterPredictionService.generateSubjectSuggestions(
      analyzedMarks,
      analyzedRisk,
    );
    final subjectMarks = <String, Map<String, double>>{};
    for (final subject in widget.prediction.selectedSubjects) {
      subjectMarks[subject] = {
        'obtained': double.parse(_obtainedCtrls[subject]!.text.trim()),
        'total': double.parse(_totalCtrls[subject]!.text.trim()),
      };
    }

    var shouldRetry = false;
    if (mounted) {
      setState(() => _saving = true);
    }

    try {
      final canSave = await NetworkGuardService.requireInternet(
        context,
        message:
            'Internet required to save prediction. Please reconnect and try again.',
        dedupeKey: 'save_step2_prediction',
      );
      if (!canSave) {
        return;
      }

      final authService = AuthService();
      final uid =
          authService.currentUser?.uid ??
          (await authService.requireCurrentUser().timeout(_requestTimeout)).uid;
      final isDirectFinal = widget.prediction.status == 'direct_final_pending';

      await FirestoreService()
          .saveStep2Prediction(
            uid: uid,
            course: widget.prediction.course ?? 'IT',
            classLevel: widget.prediction.classLevel,
            semester: widget.prediction.semester,
            subjects: widget.prediction.selectedSubjects,
            subjectMarks: subjectMarks,
            subjectPercentages: analyzedMarks,
            subjectRisk: analyzedRisk,
            overallRiskLevel: overallRiskLevel,
            gpaEstimate: gpaEstimate,
            suggestions: suggestions,
            directStep2: isDirectFinal,
          )
          .timeout(_requestTimeout);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Final semester prediction saved successfully.'),
          backgroundColor: Colors.green,
        ),
      );
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => SemesterPredictionOverviewScreen(
            classLevel: widget.prediction.classLevel,
            semester: widget.prediction.semester,
            initialPredictionType: 'final_marks',
            showHistoryButton: true,
            showBackToSelectionButton: true,
          ),
        ),
      );
    } on TimeoutException {
      shouldRetry = await _showRetryDialog(_saveRetryMessage);
    } on StateError catch (e) {
      final message = e.toString().replaceFirst('Bad state: ', '');
      await _showMessageDialog(
        message.contains('already been completed')
            ? 'Prediction Already Completed'
            : 'Prediction Restricted',
        message,
      );
    } on FirebaseException catch (e) {
      if (!mounted) return;
      if (e.code == 'permission-denied') {
        await _showMessageDialog(
          'Permission Denied',
          'Unable to save final marks prediction right now. Please sign in again and try once more.',
        );
        return;
      }
      shouldRetry = await _showRetryDialog(_saveRetryMessage);
    } catch (e) {
      if (!mounted) return;
      shouldRetry = await _showRetryDialog(_saveRetryMessage);
    } finally {
      if (mounted) setState(() => _saving = false);
    }

    if (shouldRetry && mounted) {
      unawaited(_submitStep2());
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScreenShell(
      title: 'Final Semester Marks Prediction',
      subtitle: 'Step 2 of 2',
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppSurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Semester ${widget.prediction.semester} - ${widget.prediction.classLevel} (${widget.prediction.course ?? '-'})',
                    style: const TextStyle(
                      color: AppUiColors.title,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Course: ${AcademicCatalog.courseLabel(widget.prediction.course)}. Enter obtained and total marks for each subject to complete the final semester prediction.',
                    style: TextStyle(color: AppUiColors.body),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            ...widget.prediction.selectedSubjects.map((subject) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AppSurfaceCard(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              subject,
                              style: const TextStyle(
                                color: AppUiColors.title,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (_subjectRisk[subject] != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE7EEFF),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                _subjectRisk[subject]!,
                                style: const TextStyle(
                                  color: AppUiColors.primaryBlue,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _obtainedCtrls[subject],
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              onChanged: (_) => _recomputeRiskPreview(),
                              decoration: const InputDecoration(
                                labelText: 'Obtained',
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _totalCtrls[subject],
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              onChanged: (_) => _recomputeRiskPreview(),
                              decoration: const InputDecoration(
                                labelText: 'Total',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _saving ? null : _submitStep2,
                child: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation(Colors.white),
                        ),
                      )
                    : const Text('Show Final Marks Prediction'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
