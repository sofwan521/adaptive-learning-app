import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/error/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/repositories/teacher_repository_impl.dart';
import '../../../domain/models/class_info.dart';
import '../../auth/application/auth_controller.dart';
import '../application/teacher_class_controller.dart';

enum _ClassAction { edit, delete }

/// Daftar kelas guru: buat, lihat, edit nama, hapus, dan buka detail.
class TeacherClassesScreen extends ConsumerStatefulWidget {
  const TeacherClassesScreen({super.key});

  @override
  ConsumerState<TeacherClassesScreen> createState() =>
      _TeacherClassesScreenState();
}

class _TeacherClassesScreenState extends ConsumerState<TeacherClassesScreen> {
  late Future<List<ClassInfo>> _classesFuture;

  @override
  void initState() {
    super.initState();
    _classesFuture = _load();
  }

  Future<List<ClassInfo>> _load() async {
    return ref.read(teacherRepositoryProvider).classes();
  }

  void _reload() {
    setState(() {
      _classesFuture = _load();
    });
  }

  Future<void> _showClassDialog([ClassInfo? classInfo]) async {
    final saved = await showDialog<ClassInfo>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => _ClassFormDialog(classInfo: classInfo),
    );
    if (!mounted) return;
    if (saved != null) {
      _reload();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              classInfo == null
                  ? 'Kelas "${saved.name}" dibuat. Kode: ${saved.joinCode}'
                  : 'Nama kelas berhasil diubah menjadi "${saved.name}".',
            ),
          ),
        );
    }
  }

  Future<void> _showDeleteDialog(ClassInfo classInfo) async {
    final deleted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _DeleteClassDialog(classInfo: classInfo),
    );
    if (!mounted || deleted != true) return;
    _reload();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text('Kelas "${classInfo.name}" berhasil dihapus.')),
      );
  }

  void _onClassAction(_ClassAction action, ClassInfo classInfo) {
    switch (action) {
      case _ClassAction.edit:
        _showClassDialog(classInfo);
      case _ClassAction.delete:
        _showDeleteDialog(classInfo);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Kelas Saya')),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('class-create-fab'),
        icon: const Icon(Icons.add),
        label: const Text('Buat Kelas'),
        onPressed: () => _showClassDialog(),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: FutureBuilder<List<ClassInfo>>(
                future: _classesFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const LoadingView(
                      message: 'Memuat kelas…',
                    );
                  }
                  if (snapshot.hasError) {
                    return ErrorView(
                      message: _messageOf(snapshot.error),
                      onRetry: _reload,
                    );
                  }
                  final classes = snapshot.data ?? [];
                  if (classes.isEmpty) {
                    return const EmptyView(
                      message: 'Belum ada kelas. Buat kelas pertamamu '
                          'lalu bagikan kodenya ke siswa.',
                      icon: Icons.class_outlined,
                    );
                  }
                  return RefreshIndicator(
                    onRefresh: () async => _reload(),
                    child: ListView.separated(
                      itemCount: classes.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final classInfo = classes[index];
                        return AppCard(
                          onTap: () => context.push(
                            AppRoutes.teacherClassDetail(classInfo.id),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      classInfo.name,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${classInfo.memberCount} siswa • '
                                      'Kode: ${classInfo.joinCode}',
                                      style:
                                          Theme.of(context).textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              PopupMenuButton<_ClassAction>(
                                key: Key('class-menu-${classInfo.id}'),
                                tooltip: 'Kelola kelas ${classInfo.name}',
                                onSelected: (action) =>
                                    _onClassAction(action, classInfo),
                                itemBuilder: (context) => const [
                                  PopupMenuItem(
                                    value: _ClassAction.edit,
                                    child: Text('Edit Kelas'),
                                  ),
                                  PopupMenuItem(
                                    value: _ClassAction.delete,
                                    child: Text('Hapus Kelas'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            AppButton(
              label: 'Keluar',
              variant: AppButtonVariant.secondary,
              icon: Icons.logout,
              onPressed: () =>
                  ref.read(authControllerProvider.notifier).signOut(),
            ),
          ],
        ),
      ),
    );
  }

  String _messageOf(Object? error) {
    if (error is AppException) return error.message;
    return 'Gagal memuat kelas. Silakan coba lagi.';
  }
}

/// Dialog buat atau edit nama kelas.
///
/// StatefulWidget mandiri agar [TextEditingController] hidup selama
/// animasi buka/tutup dialog dan dibuang tepat saat dialog lepas.
class _ClassFormDialog extends ConsumerStatefulWidget {
  final ClassInfo? classInfo;

  const _ClassFormDialog({this.classInfo});

  @override
  ConsumerState<_ClassFormDialog> createState() => _ClassFormDialogState();
}

class _ClassFormDialogState extends ConsumerState<_ClassFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.classInfo?.name ?? '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    final saved = await ref
        .read(teacherClassControllerProvider.notifier)
        .save(_controller.text, classId: widget.classInfo?.id);
    if (mounted && saved != null) Navigator.of(context).pop(saved);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(teacherClassControllerProvider);
    final editing = widget.classInfo != null;
    return PopScope(
      canPop: !state.isLoading,
      child: AlertDialog(
        title: Text(editing ? 'Edit Kelas' : 'Buat Kelas Baru'),
        scrollable: true,
        content: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                key: const Key('class-name-field'),
                controller: _controller,
                enabled: !state.isLoading,
                decoration: const InputDecoration(
                  labelText: 'Nama kelas',
                  hintText: 'cth. Matematika 7A',
                ),
                validator: (value) {
                  if ((value ?? '').trim().isEmpty) {
                    return 'Nama kelas tidak boleh kosong.';
                  }
                  return null;
                },
              ),
              if (state.hasError) _ClassActionError(error: state.error),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed:
                state.isLoading ? null : () => Navigator.of(context).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            key: Key(editing ? 'class-edit-submit' : 'class-create-submit'),
            onPressed: state.isLoading ? null : _submit,
            child: Text(state.isLoading
                ? 'Menyimpan...'
                : (editing ? 'Simpan' : 'Buat')),
          ),
        ],
      ),
    );
  }
}

class _DeleteClassDialog extends ConsumerWidget {
  final ClassInfo classInfo;

  const _DeleteClassDialog({required this.classInfo});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(teacherClassControllerProvider);
    return PopScope(
      canPop: !state.isLoading,
      child: AlertDialog(
        title: const Text('Hapus Kelas?'),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Kelas "${classInfo.name}" dan seluruh keanggotaannya akan '
                'dihapus. Progres belajar siswa tetap tersimpan. '
                'Tindakan ini tidak dapat dibatalkan.'),
            if (state.hasError) _ClassActionError(error: state.error),
          ],
        ),
        actions: [
          TextButton(
            onPressed:
                state.isLoading ? null : () => Navigator.of(context).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            key: const Key('class-delete-confirm'),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: state.isLoading
                ? null
                : () async {
                    final deleted = await ref
                        .read(teacherClassControllerProvider.notifier)
                        .delete(classInfo.id);
                    if (context.mounted && deleted) {
                      Navigator.of(context).pop(true);
                    }
                  },
            child: Text(state.isLoading ? 'Menghapus...' : 'Hapus'),
          ),
        ],
      ),
    );
  }
}

class _ClassActionError extends StatelessWidget {
  final Object? error;

  const _ClassActionError({required this.error});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Semantics(
        liveRegion: true,
        child: Text(
          error is AppException
              ? (error as AppException).message
              : 'Terjadi kesalahan. Silakan coba lagi.',
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      ),
    );
  }
}
