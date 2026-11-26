import 'package:flutter/material.dart';
import 'package:turistar_admin/app/theme.dart';

enum ReviewStatusTone {
  pending(Color(0xFF805009), Color(0xFFFFF2D9), Icons.schedule_rounded),
  inReview(AppColors.blue, AppColors.paleBlue, Icons.fact_check_outlined),
  approved(
    Color(0xFF146348),
    Color(0xFFE6F6EE),
    Icons.check_circle_outline_rounded,
  ),
  rejected(Color(0xFF982D38), Color(0xFFFDEEF0), Icons.block_outlined);

  const ReviewStatusTone(this.foreground, this.background, this.icon);

  final Color foreground;
  final Color background;
  final IconData icon;
}

class ReviewStatusBadge extends StatelessWidget {
  const ReviewStatusBadge({required this.label, required this.tone, super.key});

  final String label;
  final ReviewStatusTone tone;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: tone.background,
      borderRadius: BorderRadius.circular(AppRadii.pill),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(tone.icon, size: 16, color: tone.foreground),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(color: tone.foreground, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}
