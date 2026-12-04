import 'package:flutter/material.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';

/// Canonical uniform 4-tab destinations shared across all roles in V3.
enum V3DockTab { beranda, peta, jadwal, wilayah }

/// Immutable tab specification for [V3FloatingPillDock].
@immutable
class V3DockItem {
  const V3DockItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
  });

  final String label;
  final IconData icon;
  final IconData activeIcon;

  /// Canonical 4 V3 tabs matching `DESIGN.md` Section 11.1.
  static const List<V3DockItem> defaults = <V3DockItem>[
    V3DockItem(
      label: 'Beranda',
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
    ),
    V3DockItem(
      label: 'Peta',
      icon: Icons.map_outlined,
      activeIcon: Icons.map_rounded,
    ),
    V3DockItem(
      label: 'Jadwal',
      icon: Icons.calendar_month_outlined,
      activeIcon: Icons.calendar_month_rounded,
    ),
    V3DockItem(
      label: 'Wilayah',
      icon: Icons.shield_outlined,
      activeIcon: Icons.shield_rounded,
    ),
  ];
}

/// Uniform 4-tab floating pill bottom dock (`Beranda | Peta | Jadwal | Wilayah`).
class V3FloatingPillDock extends StatelessWidget {
  const V3FloatingPillDock({
    super.key,
    required this.selectedIndex,
    required this.onDestinationSelected,
    this.items = V3DockItem.defaults,
  });

  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final List<V3DockItem> items;

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final safeIndex = items.isEmpty
        ? 0
        : selectedIndex.clamp(0, items.length - 1);

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(
        CivicTokens.spaceXl,
        CivicTokens.spaceSm,
        CivicTokens.spaceXl,
        CivicTokens.spaceLg,
      ),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: tokens.dockBackground,
              borderRadius: BorderRadius.circular(CivicTokens.radiusFull),
              boxShadow: isDark
                  ? const <BoxShadow>[]
                  : const <BoxShadow>[
                      BoxShadow(
                        color: Color(0x240F172A),
                        blurRadius: 24,
                        offset: Offset(0, 8),
                      ),
                    ],
            ),
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Row(
                children: [
                  for (var i = 0; i < items.length; i++)
                    Expanded(
                      flex: i == safeIndex ? 4 : 3,
                      child: _DockTabButton(
                        item: items[i],
                        isSelected: i == safeIndex,
                        activeBg: tokens.dockActiveBackground,
                        activeFg: tokens.dockActiveForeground,
                        inactiveFg: tokens.dockInactiveForeground,
                        onTap: () => onDestinationSelected(i),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DockTabButton extends StatelessWidget {
  const _DockTabButton({
    required this.item,
    required this.isSelected,
    required this.activeBg,
    required this.activeFg,
    required this.inactiveFg,
    required this.onTap,
  });

  final V3DockItem item;
  final bool isSelected;
  final Color activeBg;
  final Color activeFg;
  final Color inactiveFg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = isSelected ? activeFg : inactiveFg;
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      button: true,
      selected: isSelected,
      label: item.label,
      child: Material(
        color: isSelected ? activeBg : Colors.transparent,
        borderRadius: BorderRadius.circular(CivicTokens.radiusFull),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(CivicTokens.radiusFull),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: CivicTokens.minTapTarget,
              minWidth: CivicTokens.minCompactTapTarget,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isSelected ? item.activeIcon : item.icon,
                    size: 18,
                    color: fg,
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      item.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      softWrap: false,
                      style: textTheme.labelSmall?.copyWith(
                        color: fg,
                        fontWeight: isSelected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
