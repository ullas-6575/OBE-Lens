import 'package:flutter/material.dart';
import '../services/ocr_service.dart';
import 'models.dart';
import 'repository.dart';
import 'ui.dart';
import 'exam_pages.dart';
import 'report_page.dart';
import 'scan_pages.dart';

class CourseListPage extends StatefulWidget {
  final WorkflowRepository repository;
  final bool isAdmin;
  final BaseOcrService? ocrService;
  const CourseListPage(
      {super.key,
      required this.repository,
      required this.isAdmin,
      this.ocrService});
  @override
  State<CourseListPage> createState() => _CourseListPageState();
}

class _CourseListPageState extends State<CourseListPage> {
  late Future<List<(Course, Offering?)>> _courses = _loadCourses();
  final _search = TextEditingController();

  Future<List<(Course, Offering?)>> _loadCourses() async {
    final courses = await widget.repository.courses();
    if (widget.isAdmin) return [for (final course in courses) (course, null)];
    final offerings = await Future.wait(
        courses.map((course) => widget.repository.offerings(course.id)));
    return [
      for (var index = 0; index < courses.length; index++)
        for (final offering in offerings[index]) (courses[index], offering),
    ];
  }

  void _reload() => setState(() {
        _courses = _loadCourses();
      });

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => WorkflowPage(
          title: widget.isAdmin ? 'Manage courses' : 'Assigned courses',
          children: [
            if (widget.isAdmin)
              TextField(
                  controller: _search,
                  decoration: const InputDecoration(
                      labelText: 'Search by course ID',
                      prefixIcon: Icon(Icons.search)),
                  onChanged: (_) => setState(() {})),
            if (widget.isAdmin)
              FilledButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('Add course'),
                  onPressed: () async {
                    await openPage(
                        context, CourseEditor(repository: widget.repository));
                    if (mounted) _reload();
                  }),
            LoadView(
                future: _courses,
                retry: _reload,
                builder: (courses) {
                  final query = _search.text.trim().toLowerCase();
                  final visible = courses.where((entry) {
                    if (query.isEmpty) return true;
                    final course = entry.$1;
                    return course.code.toLowerCase().contains(query) ||
                        course.id.toLowerCase().contains(query) ||
                        course.title.toLowerCase().contains(query);
                  }).toList();
                  return Column(children: [
                    if (visible.isEmpty) const Text('No matching courses.'),
                    for (final (course, offering) in visible)
                      ActionTile(
                          '${course.code} · ${course.title}',
                          offering?.label ??
                              (course.archived
                                  ? 'Archived · historical results'
                                  : '${course.outcomes.length} course outcomes'),
                          Icons.menu_book, () async {
                        await openPage(
                            context,
                            offering != null
                                ? OfferingPage(
                                    repository: widget.repository,
                                    course: course,
                                    offering: offering,
                                    isAdmin: widget.isAdmin,
                                    ocrService: widget.ocrService)
                                : CoursePage(
                                    repository: widget.repository,
                                    course: course,
                                    isAdmin: widget.isAdmin,
                                    ocrService: widget.ocrService));
                        if (mounted) _reload();
                      }),
                  ]);
                })
          ]);
}

class CourseEditor extends StatefulWidget {
  final WorkflowRepository repository;
  final Course? course;
  const CourseEditor({super.key, required this.repository, this.course});
  @override
  State<CourseEditor> createState() => _CourseEditorState();
}

class _CourseEditorState extends State<CourseEditor> {
  final _form = GlobalKey<FormState>();
  late final _code = TextEditingController(text: widget.course?.code);
  late final _title = TextEditingController(text: widget.course?.title);
  late final List<CourseOutcome> _outcomes = [...?widget.course?.outcomes];
  late final bool _archived = widget.course?.archived ?? false;
  bool _busy = false;
  String _year = '1', _term = '1';

  void _addOutcome() {
    final nextNumber = _outcomes.fold<int>(0, (largest, outcome) {
          final number = int.parse(outcome.code.substring(2));
          return number > largest ? number : largest;
        }) +
        1;
    setState(() => _outcomes.add(CourseOutcome('CO$nextNumber', '', [])));
  }

  @override
  void dispose() {
    _code.dispose();
    _title.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await widget.repository.saveCourse(
          id: widget.course?.id,
          code: _code.text,
          title: _title.text,
          outcomes: _outcomes,
          archived: _archived,
          year: _year,
          term: _term);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      WorkflowPage(title: 'Course configuration', children: [
        Form(
            key: _form,
            child: Column(children: [
              TextFormField(
                  controller: _code,
                  decoration: const InputDecoration(labelText: 'Course code'),
                  validator: (v) => v!.trim().isEmpty ? 'Required' : null),
              TextFormField(
                  controller: _title,
                  decoration: const InputDecoration(labelText: 'Course title'),
                  validator: (v) => v!.trim().isEmpty ? 'Required' : null),
              if (widget.course == null) ...[
                DropdownButtonFormField<String>(
                    value: _year,
                    decoration: const InputDecoration(labelText: 'Year'),
                    items: [
                      for (var year = 1; year <= 4; year++)
                        DropdownMenuItem(value: '$year', child: Text('$year'))
                    ],
                    onChanged: _busy
                        ? null
                        : (value) => setState(() => _year = value!)),
                DropdownButtonFormField<String>(
                    value: _term,
                    decoration: const InputDecoration(labelText: 'Term'),
                    items: [
                      for (var term = 1; term <= 2; term++)
                        DropdownMenuItem(value: '$term', child: Text('$term'))
                    ],
                    onChanged: _busy
                        ? null
                        : (value) => setState(() => _term = value!)),
              ],
            ])),
        Text('Course outcomes and CO–PO mapping',
            style: Theme.of(context).textTheme.titleLarge),
        const Text(
            'Add the course outcomes used by this course. Statements are optional. Select each linked PO; reports treat checked links equally.'),
        OutlinedButton.icon(
            onPressed: _busy ? null : _addOutcome,
            icon: const Icon(Icons.add),
            label: const Text('Add CO')),
        SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
                horizontalMargin: 12,
                columnSpacing: 12,
                dataRowMinHeight: 64,
                dataRowMaxHeight: 96,
                columns: [
                  const DataColumn(label: Text('Course Outcomes')),
                  const DataColumn(label: Text('CO statement (optional)')),
                  const DataColumn(label: Text('Remove')),
                  for (final po in programOutcomeCodes)
                    DataColumn(label: Text(po)),
                ],
                rows: [
                  for (var index = 0; index < _outcomes.length; index++)
                    _outcomeRow(index),
                ])),
        FilledButton(
            onPressed: _busy ? null : _save,
            child: Text(_busy ? 'Saving…' : 'Save course')),
      ]);

  DataRow _outcomeRow(int index) {
    final outcome = _outcomes[index];
    final code = outcome.code;
    return DataRow(key: ValueKey(code), cells: [
      DataCell(Text(code)),
      DataCell(SizedBox(
          width: 260,
          child: TextFormField(
              key: ValueKey('$code-statement'),
              initialValue: outcome.description,
              enabled: !_busy,
              maxLines: 2,
              decoration:
                  InputDecoration(labelText: '$code statement (optional)'),
              onChanged: (value) => _outcomes[index] =
                  CourseOutcome(code, value, _outcomes[index].pos)))),
      DataCell(IconButton(
          tooltip: 'Remove $code',
          icon: const Icon(Icons.delete_outline),
          onPressed:
              _busy ? null : () => setState(() => _outcomes.removeAt(index)))),
      for (final po in programOutcomeCodes)
        DataCell(Checkbox(
            value: outcome.pos.contains(po),
            onChanged: _busy
                ? null
                : (selected) => setState(() {
                      final pos = [...outcome.pos];
                      if (selected == true) {
                        pos.add(po);
                      } else {
                        pos.remove(po);
                      }
                      _outcomes[index] = CourseOutcome(
                          code, _outcomes[index].description, pos);
                    }))),
    ]);
  }
}

class CoursePage extends StatefulWidget {
  final WorkflowRepository repository;
  final Course course;
  final bool isAdmin;
  final BaseOcrService? ocrService;
  const CoursePage(
      {super.key,
      required this.repository,
      required this.course,
      required this.isAdmin,
      this.ocrService});
  @override
  State<CoursePage> createState() => _CoursePageState();
}

class _CoursePageState extends State<CoursePage> {
  late Course _course = widget.course;
  late Future<List<Offering>> _offerings =
      widget.repository.offerings(_course.id);
  bool _busy = false;
  void _reload() => setState(() {
        _offerings = widget.repository.offerings(_course.id);
      });

  Future<void> _deleteCourse() async {
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('Delete course?'),
                content: const Text(
                    'A course can be deleted only when it has no exams. Its teacher assignments will also be removed. Courses with exam or result history cannot be deleted.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Delete course')),
                ]));
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.repository.deleteCourse(_course.id);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      WorkflowPage(title: '${_course.code} · Course', children: [
        Text(_course.title),
        if (widget.isAdmin)
          OutlinedButton(
              onPressed: _busy ? null : _deleteCourse,
              child: const Text('Delete course')),
        if (widget.isAdmin)
          OutlinedButton(
              onPressed: () async {
                final changed = await openPage<bool>(
                    context,
                    CourseEditor(
                        repository: widget.repository, course: _course));
                if (changed == true) {
                  try {
                    final courses = await widget.repository.courses();
                    if (mounted) {
                      setState(() => _course =
                          courses.firstWhere((c) => c.id == _course.id));
                      _reload();
                    }
                  } catch (e) {
                    if (context.mounted) showError(context, e);
                  }
                }
              },
              child: const Text('Edit course and CO–PO mapping')),
        if (widget.isAdmin)
          LoadView(
              future: _offerings,
              retry: _reload,
              builder: (offerings) => Column(children: [
                    if (offerings.isEmpty)
                      const Text(
                          'Save the course configuration before assigning a teacher.'),
                    for (final offering in offerings)
                      Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Column(children: [
                            FilledButton.icon(
                                icon: const Icon(Icons.person_add),
                                label: Text(offerings.length == 1
                                    ? 'Assign teacher'
                                    : 'Assign teacher · ${offering.label}'),
                                onPressed: _busy
                                    ? null
                                    : () => openPage(
                                        context,
                                        AssignmentPage(
                                            repository: widget.repository,
                                            offering: offering))),
                            OutlinedButton.icon(
                                icon: const Icon(Icons.list_alt),
                                label: Text('View exams · ${offering.label}'),
                                onPressed: () => openPage(
                                    context,
                                    OfferingPage(
                                        repository: widget.repository,
                                        course: _course,
                                        offering: offering,
                                        isAdmin: true))),
                          ])),
                  ])),
      ]);
}

class OfferingPage extends StatefulWidget {
  final WorkflowRepository repository;
  final Course course;
  final Offering offering;
  final bool isAdmin;
  final BaseOcrService? ocrService;
  const OfferingPage(
      {super.key,
      required this.repository,
      required this.course,
      required this.offering,
      required this.isAdmin,
      this.ocrService});
  @override
  State<OfferingPage> createState() => _OfferingPageState();
}

class _OfferingPageState extends State<OfferingPage> {
  late Future<List<Exam>> _exams = widget.repository.exams(widget.offering.id);
  void _reload() => setState(() {
        _exams = widget.repository.exams(widget.offering.id);
      });

  Widget _adminPage(BuildContext context) => WorkflowPage(
          title: '${widget.course.code} · ${widget.offering.label}',
          children: [
            LoadView(
                future: _exams,
                retry: _reload,
                builder: (exams) => Column(children: [
                      if (exams.isEmpty)
                        const Text('No exams for this offering.'),
                      for (final exam in exams)
                        Card(
                            child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(exam.name,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium),
                                      ActionTile(
                                          'View results',
                                          'Student marks and exam summary',
                                          Icons.table_rows,
                                          () => openPage(
                                              context,
                                              ExamResultsPage(
                                                  repository: widget.repository,
                                                  course: widget.course,
                                                  offering: widget.offering,
                                                  exam: exam,
                                                  isAdmin: true))),
                                      ActionTile(
                                          'View attainment',
                                          'CO attainment levels and PO contribution',
                                          Icons.analytics,
                                          () => openPage(
                                              context,
                                              ReportPage(
                                                  repository: widget.repository,
                                                  course: widget.course,
                                                  offering: widget.offering,
                                                  exam: exam))),
                                    ])))
                    ]))
          ]);

  @override
  Widget build(BuildContext context) => widget.isAdmin
      ? _adminPage(context)
      : WorkflowPage(
          title: '${widget.course.code} · ${widget.offering.label}',
          children: [
              if (!widget.course.archived)
                FilledButton(
                    onPressed: () async {
                      await openPage(
                          context,
                          ExamEditor(
                              repository: widget.repository,
                              course: widget.course,
                              exam: Exam(
                                  id: '',
                                  offeringId: widget.offering.id,
                                  name: '')));
                      if (mounted) _reload();
                    },
                    child: const Text('Add exam')),
              LoadView(
                  future: _exams,
                  retry: _reload,
                  builder: (exams) => Column(children: [
                        if (exams.isEmpty)
                          const Text(
                              'Create an exam, then configure its questions and CO mappings.'),
                        for (final exam in exams)
                          ActionTile(
                              exam.name,
                              '${exam.questions.length} mapped question parts',
                              Icons.assignment, () async {
                            await openPage(
                                context,
                                ExamPage(
                                    repository: widget.repository,
                                    course: widget.course,
                                    offering: widget.offering,
                                    exam: exam,
                                    ocrService: widget.ocrService));
                            if (mounted) _reload();
                          }),
                      ]))
            ]);
}

class AssignmentPage extends StatefulWidget {
  final WorkflowRepository repository;
  final Offering offering;
  const AssignmentPage(
      {super.key, required this.repository, required this.offering});
  @override
  State<AssignmentPage> createState() => _AssignmentPageState();
}

class _AssignmentPageState extends State<AssignmentPage> {
  late Future<(List<Json>, List<String>)> _data = _load();
  bool _busy = false;
  Future<(List<Json>, List<String>)> _load() async => (
        await widget.repository.accounts(),
        await widget.repository.assignments(widget.offering.id)
      );
  @override
  Widget build(BuildContext context) => WorkflowPage(
          title: 'Assign teacher · ${widget.offering.label}',
          children: [
            LoadView(
                future: _data,
                retry: () => setState(() {
                      _data = _load();
                    }),
                builder: (data) => Column(children: [
                      for (final teacher in data.$1)
                        CheckboxListTile(
                            title: Text(teacher['full_name']),
                            subtitle: Text(
                                '${teacher['email']}${RegistrationStatus.of(teacher) == RegistrationStatus.approved ? '' : ' · awaiting approval'}'),
                            value: data.$2.contains(teacher['id']),
                            onChanged: _busy ||
                                    (RegistrationStatus.of(teacher) !=
                                            RegistrationStatus.approved &&
                                        !data.$2.contains(teacher['id']))
                                ? null
                                : (v) async {
                                    setState(() => _busy = true);
                                    try {
                                      await widget.repository.assign(
                                          widget.offering.id,
                                          teacher['id'],
                                          v!);
                                      if (mounted) {
                                        setState(() {
                                          _data = _load();
                                        });
                                      }
                                    } catch (e) {
                                      if (context.mounted) {
                                        showError(context, e);
                                      }
                                    } finally {
                                      if (mounted) {
                                        setState(() => _busy = false);
                                      }
                                    }
                                  }),
                    ]))
          ]);
}
