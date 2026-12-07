import 'package:flutter/material.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';

/// 16dp-radius V3 Bento summary tile for 2-column metric and quick-info grids.
class V3BentoMetricTile extends StatelessWidget {
  const V3BentoMetricTile({
    super.key,
    required this.value,
    required this.label,
    this.subtitle,
    this.leadingIcon,
    this.statusBadge,
    this.onTap,
  });

  final String value;
  final String label;
  final String? subtitle;
  final IconData? leadingIcon;
  final Widget? statusBadge;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final borderRadius = BorderRadius.circular(CivicTokens.radiusBento);

    final content = Padding(
      padding: const EdgeInsets.all(CivicTokens.spaceLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (statusBadge != null) ...[
            statusBadge!,
            const SizedBox(height: CivicTokens.spaceSm),
          ] else if (leadingIcon != null) ...[
            Icon(leadingIcon, size: 18, color: tokens.inkPrimary),
            const SizedBox(height: CivicTokens.spaceSm),
          ],
          Text(
            value,
            style: textTheme.headlineMedium?.copyWith(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              height: 1.15,
              color: tokens.inkPrimary,
            ),
          ),
          const SizedBox(height: CivicTokens.spaceXs),
          Text(
            label,
            style: textTheme.titleMedium?.copyWith(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: tokens.inkPrimary,
            ),
          ),
          if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              subtitle!,
              style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary),
            ),
          ],
        ],
      ),
    );

    if (onTap == null) {
      return Semantics(
        container: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.surface,
            borderRadius: borderRadius,
            border: Border.all(color: tokens.borderHairline, width: 1),
          ),
          child: content,
        ),
      );
    }

    return Semantics(
      button: true,
      label: '$label: $value',
      child: Material(
        color: tokens.surface,
        shape: RoundedRectangleBorder(
          borderRadius: borderRadius,
          side: BorderSide(color: tokens.borderHairline, width: 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: borderRadius,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: CivicTokens.minTapTarget,
            ),
            child: content,
          ),
        ),
      ),
    );
  }
}
