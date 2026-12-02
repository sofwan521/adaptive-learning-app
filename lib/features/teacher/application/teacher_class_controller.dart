import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_exception.dart';
import '../../../data/repositories/teacher_repository_impl.dart';
import '../../../domain/models/class_info.dart';

/// Mengelola penyimpanan kelas, status proses, dan galat untuk dialog guru.
class TeacherClassController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  Future<T?> _run<T>(Future<T> Function() operation) async {
    if (state.isLoading) return null;
    state = const AsyncLoading();
    try {
      final result = await operation();
      if (ref.mounted) state = const AsyncData(null);
      return result;
    } catch (error, stackTrace) {
      if (ref.mounted) {
        state = AsyncError(mapToAppException(error), stackTrace);
      }
      return null;
    }
  }

  Future<ClassInfo?> save(String name, {String? classId}) => _run(() {
        final repository = ref.read(teacherRepositoryProvider);
        return classId == null
            ? repository.createClass(name)
            : repository.updateClass(classId, name);
      });

  Future<bool> delete(String classId) async {
    final result = await _run(() async {
      await ref.read(teacherRepositoryProvider).deleteClass(classId);
      return true;
    });
    return result ?? false;
  }
}

final teacherClassControllerProvider =
    NotifierProvider.autoDispose<TeacherClassController, AsyncValue<void>>(
  TeacherClassController.new,
);
