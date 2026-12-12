import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'mosque_admin_controller.dart';
import 'mosque_admin_models.dart';

class CircleExpansionTile extends StatelessWidget {
  const CircleExpansionTile({
    super.key,
    required this.circle,
    required this.controller,
  });

  final MosqueCircle circle;
  final MosqueAdminController controller;

  @override
  Widget build(BuildContext context) {
    final members = controller.membersForCircle(
      circle.id,
    );

    final loading = controller.isCircleLoading(
      circle.id,
    );

    final error = controller.errorForCircle(
      circle.id,
    );

    return Container(
      key: PageStorageKey(
        'circle-${circle.id}',
      ),
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Theme.of(context).colorScheme.outlineVariant,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        leading: _CircleAvatar(
          logoUrl: circle.logoUrl,
        ),
        title: Text(
          circle.name,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
          ),
        ),
        subtitle: Text(
          circle.isActive ? 'عرض الأستاذ والطلاب' : 'حلقة غير فعالة',
        ),
        onExpansionChanged: (expanded) {
          if (expanded) {
            controller.loadMembers(
              termId: circle.termId,
              circleId: circle.id,
            );
          }
        },
        trailing: PopupMenuButton<String>(
          itemBuilder: (_) => const [
            PopupMenuItem(
              value: 'rename',
              child: Text(
                'تعديل الاسم',
              ),
            ),
            PopupMenuItem(
              value: 'logo',
              child: Text(
                'رفع شعار',
              ),
            ),
          ],
          onSelected: (value) async {
            if (value == 'rename') {
              await _renameCircle(
                context,
              );

              return;
            }

            if (value == 'logo') {
              await _pickLogo(
                context,
              );
            }
          },
        ),
        childrenPadding: const EdgeInsets.all(14),
        children: [
          if (loading)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Center(
                child: CircularProgressIndicator(),
              ),
            )
          else if (error != null)
            _CircleError(
              message: error,
              onRetry: () {
                controller.loadMembers(
                  termId: circle.termId,
                  circleId: circle.id,
                );
              },
            )
          else if (members != null)
            _CircleMembersView(
              members: members,
            ),
        ],
      ),
    );
  }

  Future<void> _renameCircle(
    BuildContext context,
  ) async {
    final textController = TextEditingController(
      text: circle.name,
    );

    final name = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('تعديل اسم الحلقة'),
          content: TextField(
            controller: textController,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'اسم الحلقة',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context);
              },
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(
                  context,
                  textController.text.trim(),
                );
              },
              child: const Text('حفظ'),
            ),
          ],
        );
      },
    );

    textController.dispose();

    if (name == null || name.trim().isEmpty) {
      return;
    }

    final success = await controller.renameCircle(
      termId: circle.termId,
      circleId: circle.id,
      name: name,
    );

    if (!context.mounted) {
      return;
    }

    _showActionResult(
      context,
      success: success,
      successMessage: 'تم تعديل اسم الحلقة بنجاح.',
    );
  }

  Future<void> _pickLogo(
    BuildContext context,
  ) async {
    final image = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
    );

    if (image == null) {
      return;
    }

    final success = await controller.uploadCircleLogo(
      termId: circle.termId,
      circleId: circle.id,
      file: File(image.path),
    );

    if (!context.mounted) {
      return;
    }

    _showActionResult(
      context,
      success: success,
      successMessage: 'تم تحديث شعار الحلقة.',
    );
  }

  void _showActionResult(
    BuildContext context, {
    required bool success,
    required String successMessage,
  }) {
    final message = success
        ? successMessage
        : controller.actionError ?? 'تعذر تنفيذ العملية.';

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
        ),
      );
  }
}

class _CircleAvatar extends StatelessWidget {
  const _CircleAvatar({
    required this.logoUrl,
  });

  final String? logoUrl;

  @override
  Widget build(BuildContext context) {
    final url = logoUrl?.trim() ?? '';

    return CircleAvatar(
      backgroundImage: url.isNotEmpty ? NetworkImage(url) : null,
      child: url.isEmpty
          ? const Icon(
              Icons.menu_book_rounded,
            )
          : null,
    );
  }
}

class _CircleMembersView extends StatelessWidget {
  const _CircleMembersView({
    required this.members,
  });

  final CircleMembers members;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _MembersSection(
          title: members.teachers.length > 1 ? 'أساتذة الحلقة' : 'أستاذ الحلقة',
          icon: Icons.school_rounded,
          members: members.teachers,
          emptyText: 'لا يوجد أستاذ مسند إلى هذه الحلقة.',
        ),
        const SizedBox(height: 18),
        _MembersSection(
          title: 'الطلاب (${members.students.length})',
          icon: Icons.groups_rounded,
          members: members.students,
          emptyText: 'لا يوجد طلاب في هذه الحلقة.',
          numbered: true,
        ),
      ],
    );
  }
}

class _MembersSection extends StatelessWidget {
  const _MembersSection({
    required this.title,
    required this.icon,
    required this.members,
    required this.emptyText,
    this.numbered = false,
  });

  final String title;
  final IconData icon;
  final List<MosqueMember> members;
  final String emptyText;
  final bool numbered;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              icon,
              color: colors.primary,
            ),
            const SizedBox(width: 8),
            Text(
              title,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 16,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (members.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(
              vertical: 8,
            ),
            child: Text(
              emptyText,
              style: TextStyle(
                color: colors.onSurfaceVariant,
              ),
            ),
          )
        else
          ...members.asMap().entries.map(
            (entry) {
              final member = entry.value;

              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  radius: 18,
                  child: numbered
                      ? Text(
                          '${entry.key + 1}',
                        )
                      : const Icon(
                          Icons.person,
                          size: 19,
                        ),
                ),
                title: Text(
                  member.fullName,
                ),
                subtitle: member.username.isEmpty
                    ? null
                    : Text(
                        '@${member.username}',
                      ),
              );
            },
          ),
      ],
    );
  }
}

class _CircleError extends StatelessWidget {
  const _CircleError({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          message,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        TextButton.icon(
          onPressed: onRetry,
          icon: const Icon(Icons.refresh),
          label: const Text('إعادة المحاولة'),
        ),
      ],
    );
  }
}
