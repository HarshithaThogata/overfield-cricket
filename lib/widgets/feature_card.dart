import 'package:material_ui/material_ui.dart';

class FeatureCard extends StatelessWidget {
  const FeatureCard({
    super.key,
    required this.title,
    required this.icon,
    required this.onTap,
    this.compact = false,
    this.description,
  });

  final String title;
  final IconData icon;
  final VoidCallback onTap;
  final bool compact;
  final String? description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final badge = DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Padding(
        padding: const EdgeInsets.all(9),
        child: Icon(icon, color: scheme.onSecondaryContainer, size: 21),
      ),
    );
    final label = Text(title, style: theme.textTheme.titleMedium);
    final detail = description == null
        ? null
        : Text(
            description!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          );
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: onTap,
        minTileHeight: compact ? 116 : 78,
        subtitle: compact ? null : detail,
        leading: compact ? null : badge,
        trailing: compact
            ? null
            : Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
        title: compact
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  badge,
                  const SizedBox(height: 7),
                  label,
                  if (detail != null) ...[const SizedBox(height: 2), detail],
                ],
              )
            : label,
      ),
    );
  }
}
