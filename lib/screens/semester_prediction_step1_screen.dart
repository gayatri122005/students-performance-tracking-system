import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../models/academic_catalog.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../services/network_guard_service.dart';
import '../services/semester_prediction_service.dart';
import '../theme/app_ui.dart';
import 'semester_prediction_overview_screen.dart';

class SemesterPredictionStep1Screen extends StatefulWidget {
  final String course;
  final String classLevel;
  final int semester;
  final List<String> selectedSubjects;

  const SemesterPredictionStep1Screen({
    super.key,
    required this.course,
    required this.classLevel,
    required this.semester,
    required this.selectedSubjects,
  });

  @override
  State<SemesterPredictionStep1Screen> createState() =>
      _SemesterPredictionStep1ScreenState();
}

class _SemesterPredictionStep1ScreenState
    extends State<SemesterPredictionStep1Screen> {
  static const Duration _requestTimeout = Duration(seconds: 10);

  late Map<String, TextEditingController> _obtainedCtrls;
  late Map<String, TextEditingController> _totalCtrls;
  Map<String, String> _subjectRisk = {};
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _obtainedCtrls = {
      for (final s in widget.selectedSubjects) s: TextEditingController(),
    };
    _totalCtrls = {
      for (final s in widget.selectedSubjects)
        s: TextEditingController(text: '100'),
    };
  }

  @override
  void dispose() {
    for (final c in _obtainedCtrls.values) {
      c.dispose();
    }
    for (final c in _totalCtrls.values) {
      c.dispose();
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

  Map<String, double>? _toPercentagesOrNull() {
    final out = <String, double>{};
    for (final subject in widget.selectedSubjects) {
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

  Future<void> _submitStep1() async {
    if (widget.selectedSubjects.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No subjects are selected for this semester yet.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final percentages = _toPercentagesOrNull();
    if (percentages == null) {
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

    final canSave = await NetworkGuardService.requireInternet(
      context,
      message: 'Internet connection is required to save class test prediction.',
      dedupeKey: 'save_step1_prediction',
    );
    if (!canSave) {
      return;
    }

    final uid = (await AuthService().requireCurrentUser(refreshToken: true).timeout(
      _requestTimeout,
    )).uid;
    final accessState = await FirestoreService()
        .fetchSemesterPredictionAccessState(
          uid: uid,
          classLevel: widget.classLevel,
          semester: widget.semester,
        )
        .timeout(_requestTimeout);
    if (!mounted) return;
    if (!accessState.canSubmitClassTest) {
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Prediction Restricted'),
          content: Text(
            accessState.isSemesterLocked
                ? 'You have already completed predictions for this semester'
                : 'Class Test Prediction is already completed for this semester.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(c).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final prediction = SemesterPredictionService.createPredictionFromStep1(
        uid: uid,
        course: widget.course,
        classLevel: widget.classLevel,
        semester: widget.semester,
        subjectMarks: percentages,
        selectedSubjects: widget.selectedSubjects,
      );

      final subjectMarks = <String, Map<String, double>>{};
      for (final subject in widget.selectedSubjects) {
        subjectMarks[subject] = {
          'obtained': double.parse(_obtainedCtrls[subject]!.text.trim()),
          'total': double.parse(_totalCtrls[subject]!.text.trim()),
        };
      }

      await FirestoreService()
          .saveStep1Prediction(
            uid: uid,
            course: widget.course,
            classLevel: widget.classLevel,
            semester: widget.semester,
            subjects: widget.selectedSubjects,
            subjectMarks: subjectMarks,
            subjectPercentages: percentages,
            subjectRisk: prediction.subjectRisk,
            overallRiskLevel: prediction.overallRiskLevel,
            gpaEstimate: prediction.gpaEstimate,
            suggestions: prediction.suggestions,
            allowDirectStep2: true,
          )
          .timeout(_requestTimeout);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Class test prediction saved.'),
          backgroundColor: Colors.green,
        ),
      );
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => SemesterPredictionOverviewScreen(
            classLevel: widget.classLevel,
            semester: widget.semester,
            initialPredictionType: 'class_test',
            showContinueButton: true,
          ),
        ),
      );
    } on TimeoutException {
      await _showMessageDialog(
        'Request Timed Out',
        'Saving class test prediction took too long. Please check your connection and try again.',
      );
    } on StateError catch (e) {
      await _showMessageDialog(
        'Prediction Restricted',
        e.toString().replaceFirst('Bad state: ', ''),
      );
    } on FirebaseException catch (e) {
      if (!mounted) return;
      if (e.code == 'permission-denied') {
        await _showMessageDialog(
          'Permission Denied',
          'Unable to save class test prediction right now. Please sign in again and try once more.',
        );
        return;
      }
      final message = e.code == 'unavailable' || e.code == 'deadline-exceeded'
          ? 'Unable to save class test prediction right now. Please retry.'
          : 'Failed to save class test prediction. Please try again.';
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Failed to save class test prediction. Please try again.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScreenShell(
      title: 'Class Test Marks Prediction',
      subtitle: 'Step 1 of 2',
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppSurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Semester ${widget.semester} - ${widget.classLevel} (${widget.course})',
                    style: const TextStyle(
                      color: AppUiColors.title,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Course: ${AcademicCatalog.courseLabel(widget.course)}. Enter obtained and total marks for each selected subject. Prediction is calculated in percentage.',
                    style: TextStyle(color: AppUiColors.body),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            ...widget.selectedSubjects.map((subject) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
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
                      const SizedBox(height: 10),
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
                onPressed: _saving ? null : _submitStep1,
                child: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation(Colors.white),
                        ),
                      )
                    : const Text('Show Class Test Prediction'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
