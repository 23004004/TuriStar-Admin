import 'package:flutter/material.dart';
import 'package:turistar_admin/app/theme.dart';

class ReviewQueueCard extends StatelessWidget {
  const ReviewQueueCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
    required this.contents,
    this.tileKey,
    super.key,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  final List<Widget> contents;
  final Key? tileKey;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Card(
      color: selected ? AppColors.paleBlue : Colors.white,
      child: Column(
        children: [
          ListTile(
            key: tileKey,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 6,
            ),
            leading: Icon(icon, color: AppColors.blue),
            title: Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(subtitle),
            trailing: Icon(
              selected ? Icons.expand_less_rounded : Icons.expand_more_rounded,
            ),
            onTap: onTap,
          ),
          if (selected) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 14, 12, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: contents,
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
