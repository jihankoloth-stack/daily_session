import 'package:mini_project/widgets/app_page_body.dart';
import 'package:flutter/material.dart';
import 'package:mini_project/core/routes/app_routes.dart';
import 'package:mini_project/core/theme/app_theme.dart';
import 'package:mini_project/models/student_model.dart';
import 'package:mini_project/providers/student_provider.dart';
import 'package:mini_project/screens/students/student_form_dialog.dart';
import 'package:mini_project/widgets/add_student_card.dart';
import 'package:mini_project/widgets/confirm_dialog.dart';
import 'package:mini_project/widgets/empty_state_widget.dart';
import 'package:provider/provider.dart';

class StudentsScreen extends StatefulWidget {
  const StudentsScreen({super.key});

  @override
  State<StudentsScreen> createState() => _StudentsScreenState();
}

class _StudentsScreenState extends State<StudentsScreen> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _confirmDelete(StudentModel student) async {
    final provider = context.read<StudentProvider>();
    final pendingCount = await provider.countPendingAssignments(student.id);
    if (!mounted) return;

    final extraMsg = pendingCount > 0
        ? '\n\n"${student.name}" has $pendingCount upcoming/pending assignment(s) which will be cleared. Past/completed session records will remain preserved.'
        : '\n\nHistorical session records for "${student.name}" will remain preserved.';

    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Delete Student?',
      message: 'Remove "${student.name}" from your student roster?$extraMsg',
    );
    if (!confirmed || !mounted) return;

    final ok = await provider.deleteStudentSafely(student.id);
    if (!mounted) return;
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${student.name} removed safely.')),
      );
    } else if (provider.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(provider.errorMessage!),
          backgroundColor: AppTheme.errorRed,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<StudentProvider>();
    final students = provider.filteredStudents;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Students'),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 14),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  '${provider.allStudents.length} total',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: AppPageBody(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _searchController,
                onChanged: provider.setSearchQuery,
                decoration: InputDecoration(
                  hintText: 'Search students by name, email, or phone...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: provider.searchQuery.isNotEmpty
                      ? IconButton(
                          onPressed: () {
                            _searchController.clear();
                            provider.setSearchQuery('');
                          },
                          icon: const Icon(Icons.clear),
                        )
                      : null,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilterChip(
                    label: Text('All (${provider.allStudents.length})'),
                    selected: !provider.activeOnly,
                    onSelected: (_) => provider.setActiveOnly(false),
                  ),
                  FilterChip(
                    label: Text('Active (${provider.activeStudents.length})'),
                    selected: provider.activeOnly,
                    onSelected: (_) => provider.setActiveOnly(true),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Expanded(
                child: provider.isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : provider.errorMessage != null &&
                          provider.allStudents.isEmpty
                    ? EmptyStateWidget(
                        icon: Icons.cloud_off_outlined,
                        title: 'Unable to Load Students',
                        subtitle: provider.errorMessage!,
                      )
                    : students.isEmpty
                    ? EmptyStateWidget(
                        icon: Icons.groups_outlined,
                        title: provider.searchQuery.isNotEmpty
                            ? 'No Matching Students'
                            : 'No Students Added Yet',
                        subtitle: provider.searchQuery.isNotEmpty
                            ? 'Try a different search term or clear your filter.'
                            : 'Add students to assign them to morning, evening, and custom session activities.',
                        actionLabel: provider.searchQuery.isEmpty
                            ? 'Add Student'
                            : null,
                        onAction: provider.searchQuery.isEmpty
                            ? () => showStudentFormSheet(context: context)
                            : null,
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 86),
                        itemCount: students.length,
                        itemBuilder: (context, index) {
                          final student = students[index];
                          return AddStudentCard(
                            student: student,
                            onTap: () => Navigator.pushNamed(
                              context,
                              AppRoutes.studentDetail,
                              arguments: student.id,
                            ),
                            onEdit: () => showStudentFormSheet(
                              context: context,
                              existing: student,
                            ),
                            onDelete: () => _confirmDelete(student),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showStudentFormSheet(context: context),
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Add Student'),
      ),
    );
  }
}
