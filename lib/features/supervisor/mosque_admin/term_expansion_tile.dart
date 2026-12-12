import 'package:flutter/material.dart';

import 'circle_expansion_tile.dart';
import 'mosque_admin_controller.dart';
import 'mosque_admin_models.dart';

class TermExpansionTile extends StatelessWidget {
  const TermExpansionTile({
    super.key,
    required this.term,
    required this.controller,
  });

  final MosqueTerm term;
  final MosqueAdminController controller;

  @override
  Widget build(BuildContext context) {
    final circles = controller.circlesForTerm(term.id);

    final loading = controller.isTermLoading(term.id);

    final error = controller.errorForTerm(term.id);

    return Card(
      key: PageStorageKey(
        'term-${term.id}',
      ),
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        leading: CircleAvatar(
          child: Icon(
            _termIcon(term.name),
          ),
        ),
        title: Text(
          term.name,
          style: const TextStyle(
            fontWeight: FontWeight.w800,
          ),
        ),
        subtitle: Text(
          term.isActive ? 'الدورة الحالية' : 'دورة سابقة',
        ),
        trailing: _TermActiveSwitch(
          term: term,
          controller: controller,
        ),
        onExpansionChanged: (expanded) {
          if (expanded) {
            controller.loadCircles(
              term.id,
            );
          }
        },
        childrenPadding: const EdgeInsets.fromLTRB(
          12,
          0,
          12,
          14,
        ),
        children: [
          if (loading)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Center(
                child: CircularProgressIndicator(),
              ),
            )
          else if (error != null)
            _TermError(
              message: error,
              onRetry: () {
                controller.loadCircles(
                  term.id,
                );
              },
            )
          else if (circles.isEmpty)
            const Padding(
              padding: EdgeInsets.all(18),
              child: Text(
                'لا توجد حلقات في هذه الدورة.',
              ),
            )
          else
            ...circles.map(
              (circle) => CircleExpansionTile(
                circle: circle,
                controller: controller,
              ),
            ),
        ],
      ),
    );
  }

  IconData _termIcon(
    String name,
  ) {
    if (name.contains('شت')) {
      return Icons.ac_unit_rounded;
    }

    if (name.contains('صيف')) {
      return Icons.wb_sunny_outlined;
    }

    return Icons.calendar_month_rounded;
  }
}

class _TermError extends StatelessWidget {
  const _TermError({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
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
      ),
    );
  }
}

class _TermActiveSwitch extends StatelessWidget {
  const _TermActiveSwitch({
    required this.term,
    required this.controller,
  });

  final MosqueTerm term;
  final MosqueAdminController controller;

  @override
  Widget build(BuildContext context) {
    final updating = controller.isUpdatingTermStatus(
      term.id,
    );

    if (updating) {
      return const SizedBox(
        width: 32,
        height: 32,
        child: Padding(
          padding: EdgeInsets.all(6),
          child: CircularProgressIndicator(
            strokeWidth: 2,
          ),
        ),
      );
    }

    return Switch.adaptive(
      value: term.isActive,
      onChanged: (value) async {
        final success = await controller.setTermActive(
          termId: term.id,
          isActive: value,
        );

        if (!context.mounted) {
          return;
        }

        if (!success) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(
                  controller.actionError ?? 'تعذر تغيير حالة الدورة.',
                ),
              ),
            );
        }
      },
    );
  }
}
