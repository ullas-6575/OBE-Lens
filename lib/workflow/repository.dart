import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/result_service.dart';
import 'models.dart';

class ResultConflict implements Exception {
  final Json previous;
  const ResultConflict(this.previous);

  @override
  String toString() =>
      'Marks already exist for this student and question group.';
}

/// Screens depend on this port; database queries stay in the Supabase adapter.
abstract interface class WorkflowRepository {
  Future<Json> profile();

  /// Every other account, for admin assignment and registration review.
  Future<List<Json>> accounts();
  Future<void> setRegistrationStatus(String id, RegistrationStatus status);
  Future<List<Course>> courses();
  Future<void> deleteCourse(String id);
  Future<void> saveCourse(
      {String? id,
      required String code,
      required String title,
      required List<CourseOutcome> outcomes,
      required bool archived,
      String year = '1',
      String term = '1'});
  Future<List<Offering>> offerings(String courseId);
  Future<List<String>> assignments(String offeringId);
  Future<void> assign(String offeringId, String teacherId, bool assigned);
  Future<List<Exam>> exams(String offeringId);
  Future<void> saveExam(Exam exam);
  Future<void> deleteExam(String examId);
  Future<List<Json>> results(String examId);
  Future<void> deleteStudentResults(String examId, String rollNo);
  Future<void> saveMarks(ScanContext context, String submissionId, String group,
      Map<String, Map<String, String>> marks,
      {Json? previous, List<String>? selectedQuestions});
}

class SupabaseWorkflowRepository implements WorkflowRepository {
  final SupabaseClient client;
  SupabaseWorkflowRepository(this.client);
  @override
  Future<Json> profile() async => Json.from(await client
      .from('profiles')
      .select()
      .eq('id', client.auth.currentUser!.id)
      .single());
  @override
  Future<List<Json>> accounts() async => await client
      .from('profiles')
      .select()
      .neq('id', client.auth.currentUser!.id)
      .order('full_name');
  @override
  Future<void> setRegistrationStatus(
      String id, RegistrationStatus status) async {
    try {
      final rows = await client
          .from('profiles')
          .update({'status': status.name})
          .eq('id', id)
          .select('id');
      if (rows.isEmpty) _throwRegistrationUpdateDenied();
    } on PostgrestException catch (error) {
      // Projects without the registration-status migration only have the
      // approved boolean; keeping approval working is better than failing.
      if (error.code != 'PGRST204' && error.code != '42703') rethrow;
      final rows = await client
          .from('profiles')
          .update({'approved': status == RegistrationStatus.approved})
          .eq('id', id)
          .select('id');
      if (rows.isEmpty) _throwRegistrationUpdateDenied();
    }
  }

  Never _throwRegistrationUpdateDenied() => throw StateError(
      'No account was updated. Confirm the latest Supabase migrations are applied and this session belongs to an administrator.');

  @override
  Future<List<Course>> courses() async =>
      (await client.from('courses').select().order('code'))
          .map(Course.fromJson)
          .toList();
  @override
  Future<void> deleteCourse(String id) async {
    try {
      await client.rpc('delete_unused_course', params: {'p_course_id': id});
    } on PostgrestException catch (error) {
      if (error.code == '23503') {
        throw StateError(
            'This course has exams and cannot be deleted while they exist.');
      }
      rethrow;
    }
  }

  @override
  Future<void> saveCourse(
      {String? id,
      required String code,
      required String title,
      required List<CourseOutcome> outcomes,
      required bool archived,
      String year = '1',
      String term = '1'}) async {
    await client.rpc('save_course_configuration', params: {
      'p_course_id': id,
      'p_code': code.trim(),
      'p_title': title.trim(),
      'p_archived': archived,
      'p_outcomes': outcomes.map((c) => c.toJson()).toList(),
      'p_year': year,
      'p_term': term,
    });
  }

  @override
  Future<List<Offering>> offerings(String courseId) async => (await client
          .from('offerings')
          .select()
          .eq('course_id', courseId)
          .order('academic_year', ascending: false))
      .map(Offering.fromJson)
      .toList();
  @override
  Future<List<String>> assignments(String offeringId) async => (await client
          .from('teaching_assignments')
          .select('teacher_id')
          .eq('offering_id', offeringId))
      .map((e) => e['teacher_id'] as String)
      .toList();
  @override
  Future<void> assign(
      String offeringId, String teacherId, bool assigned) async {
    if (assigned) {
      await client
          .from('teaching_assignments')
          .upsert({'offering_id': offeringId, 'teacher_id': teacherId});
    } else {
      await client
          .from('teaching_assignments')
          .delete()
          .eq('offering_id', offeringId)
          .eq('teacher_id', teacherId);
    }
  }

  @override
  Future<List<Exam>> exams(String offeringId) async => (await client
          .from('exams')
          .select()
          .eq('offering_id', offeringId)
          .order('name'))
      .map(Exam.fromJson)
      .toList();
  @override
  Future<void> saveExam(Exam exam) async {
    final data = {
      'offering_id': exam.offeringId,
      'name': exam.name.trim(),
      'questions': exam.questions.map((q) => q.toJson()).toList(),
      'required_groups': exam.requiredGroups,
      'policy': exam.policy.toJson()
    };
    if (exam.id.isEmpty) {
      await client.from('exams').insert(data);
    } else {
      final rows = await client
          .from('exams')
          .update(data)
          .eq('id', exam.id)
          .eq('revision', exam.revision)
          .select('id');
      if (rows.isEmpty) {
        throw StateError(
            'Exam changed or access was removed. Reload before editing.');
      }
    }
  }

  @override
  Future<void> deleteExam(String examId) async {
    await client.rpc('delete_exam', params: {'p_exam_id': examId});
  }

  @override
  Future<List<Json>> results(String examId) async {
    // Page explicitly: PostgREST's default row cap must not truncate reports.
    final rows = <Json>[];
    for (var offset = 0;; offset += 500) {
      final page = await client
          .from('results')
          .select()
          .eq('exam_id', examId)
          .order('id')
          .range(offset, offset + 499);
      rows.addAll(page);
      if (page.length < 500) return rows;
    }
  }

  @override
  Future<void> deleteStudentResults(String examId, String rollNo) async {
    await client.rpc('delete_exam_student_results', params: {
      'p_exam_id': examId,
      'p_roll_no': rollNo.trim(),
    });
  }

  @override
  Future<void> saveMarks(ScanContext context, String submissionId, String group,
      Map<String, Map<String, String>> marks,
      {Json? previous, List<String>? selectedQuestions}) async {
    final error = context.validateMarks(group, marks);
    if (error != null) throw FormatException(error);
    final selected =
        context.exam.countedQuestions(group, selectedQuestions, marks);
    if (selected == null) {
      throw const FormatException('Select exactly three questions to count.');
    }
    final response = await client.rpc('save_question_group', params: {
      'p_exam_id': context.exam.id,
      'p_roll_no': context.rollNo,
      'p_submission_id': submissionId,
      'p_table_type': group,
      'p_marks': marks,
      'p_exam_revision': context.exam.revision,
      'p_selected_questions': selected,
      if (previous != null) ...{
        'p_result_id': previous['id'],
        'p_result_revision': previous['revision'],
      },
    });
    if (response is Map && response['status'] == 'conflict') {
      throw ResultConflict(Json.from(response['previous'] as Map));
    }
  }
}

/// Keeps the existing scanner's persistence contract intact.
class ExamResultService implements ResultService {
  final WorkflowRepository repository;
  final ScanContext context;
  const ExamResultService(this.repository, this.context);
  @override
  Future<List<Json>> fetchResults() => repository.results(context.exam.id);
  @override
  Future<void> saveResult(
          {required String rollNo,
          required String submissionId,
          required String tableType,
          required Map<String, Map<String, String>> marks,
          required double grandTotal,
          String? imagePath}) =>
      repository.saveMarks(context, submissionId, tableType, marks);
}
