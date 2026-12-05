import 'package:flutter/material.dart';
import '../services/ocr_service.dart';
import 'models.dart';
import 'registration_page.dart';
import 'repository.dart';
import 'ui.dart';
import 'course_pages.dart';

class Dashboard extends StatefulWidget {
  final WorkflowRepository repository;
  final bool isAdmin;
  final BaseOcrService? ocrService;
  const Dashboard(
      {super.key,
      required this.repository,
      required this.isAdmin,
      this.ocrService});
  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  late Future<Json> _profile = widget.repository.profile();

  void _reloadProfile() => setState(() {
        _profile = widget.repository.profile();
      });

  Widget _welcome(Json profile) => Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Text('Welcome, ${profile['full_name']}',
          style: Theme.of(context).textTheme.headlineSmall));

  /// New and rejected accounts see only this notice until an admin decides.
  Widget _registrationNotice(Json profile) {
    final theme = Theme.of(context);
    final rejected =
        RegistrationStatus.of(profile) == RegistrationStatus.rejected;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Icon(rejected ? Icons.block : Icons.hourglass_top,
                size: 40, color: theme.colorScheme.primary),
            const SizedBox(height: 12),
            Text(
              rejected
                  ? 'Your registration was rejected. Contact an administrator.'
                  : 'Your account is awaiting teacher approval.',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            FilledButton.tonal(
                onPressed: _reloadProfile, child: const Text('Check approval')),
          ],
        ),
      ),
    );
  }

  Widget _adminDashboard(Json profile) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _welcome(profile),
          ActionTile(
              'Manage courses',
              'Create courses, set CO–PO links, and assign teachers',
              Icons.school,
              () => openPage(
                  context,
                  CourseListPage(
                      repository: widget.repository,
                      isAdmin: true,
                      ocrService: widget.ocrService))),
          ActionTile(
              'Registrations',
              'Approve or reject new accounts before they can sign in',
              Icons.how_to_reg,
              () => openPage(
                  context, RegistrationsPage(repository: widget.repository))),
        ],
      );

  Widget _teacherDashboard(Json profile) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _welcome(profile),
          ActionTile(
              'Assigned courses',
              'Map questions, scan marks with OCR, and view course results',
              Icons.school,
              () => openPage(
                  context,
                  CourseListPage(
                      repository: widget.repository,
                      isAdmin: false,
                      ocrService: widget.ocrService))),
        ],
      );

  @override
  Widget build(BuildContext context) => WorkflowPage(
          title: widget.isAdmin ? 'Admin dashboard' : 'Teacher dashboard',
          children: [
            LoadView(
                future: _profile,
                retry: _reloadProfile,
                builder: (profile) {
                  if (!widget.isAdmin &&
                      RegistrationStatus.of(profile) !=
                          RegistrationStatus.approved) {
                    return _registrationNotice(profile);
                  }
                  return widget.isAdmin
                      ? _adminDashboard(profile)
                      : _teacherDashboard(profile);
                })
          ]);
}
