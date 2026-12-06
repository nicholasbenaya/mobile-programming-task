import 'package:flutter/material.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';

/// Canonical uniform 4-tab destinations shared across all roles.
enum V3DockTab { beranda, peta, jadwal, profil }

/// Immutable tab specification for [V3FloatingPillDock].
@immutable
class V3DockItem {
  const V3DockItem({
    required this.tab,
    required this.label,
    required this.icon,
    required this.activeIcon,
  });

  final V3DockTab tab;
  final String label;
  final IconData icon;
  final IconData activeIcon;

  /// Canonical 4 uniform tabs matching `DESIGN.md` Section 11.
  static const List<V3DockItem> defaults = <V3DockItem>[
    V3DockItem(
      tab: V3DockTab.beranda,
      label: 'Beranda',
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
    ),
    V3DockItem(
      tab: V3DockTab.peta,
      label: 'Peta',
      icon: Icons.map_outlined,
      activeIcon: Icons.map_rounded,
    ),
    V3DockItem(
      tab: V3DockTab.jadwal,
      label: 'Jadwal',
      icon: Icons.calendar_month_outlined,
      activeIcon: Icons.calendar_month_rounded,
    ),
    V3DockItem(
      tab: V3DockTab.profil,
      label: 'Profil',
      icon: Icons.person_outline_rounded,
      activeIcon: Icons.person_rounded,
    ),
  ];
}

/// Uniform 4-tab Expanding Pill Bottom Dock (`Beranda | Peta | Jadwal | Profil`).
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
        CivicTokens.spaceLg,
        CivicTokens.spaceSm,
        CivicTokens.spaceLg,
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
                        color: Color(0x24181A1B),
                        blurRadius: 20,
                        offset: Offset(0, 6),
                      ),
                    ],
            ),
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (var i = 0; i < items.length; i++)
                    if (i == safeIndex)
                      Flexible(
                        child: _DockTabButton(
                          item: items[i],
                          isSelected: true,
                          activeBg: tokens.dockActiveBackground,
                          activeFg: tokens.dockActiveForeground,
                          inactiveFg: tokens.dockInactiveForeground,
                          onTap: () => onDestinationSelected(i),
                        ),
                      )
                    else
                      _DockTabButton(
                        item: items[i],
                        isSelected: false,
                        activeBg: tokens.dockActiveBackground,
                        activeFg: tokens.dockActiveForeground,
                        inactiveFg: tokens.dockInactiveForeground,
                        onTap: () => onDestinationSelected(i),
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

  static const Duration _animDuration = Duration(milliseconds: 200);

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
      excludeSemantics: true,
      child: Tooltip(
        message: item.label,
        excludeFromSemantics: true,
        child: Material(
          key: ValueKey<String>('dock-tab-${item.tab.name}'),
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(CivicTokens.radiusFull),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(CivicTokens.radiusFull),
            child: AnimatedContainer(
              duration: _animDuration,
              curve: Curves.easeOutCubic,
              constraints: const BoxConstraints(
                minWidth: CivicTokens.minTapTarget,
                minHeight: CivicTokens.minTapTarget,
              ),
              decoration: BoxDecoration(
                color: isSelected ? activeBg : Colors.transparent,
                borderRadius: BorderRadius.circular(CivicTokens.radiusFull),
              ),
              padding: EdgeInsets.symmetric(
                horizontal: isSelected ? 14 : 12,
                vertical: 10,
              ),
              child: AnimatedSize(
                duration: _animDuration,
                curve: Curves.easeOutCubic,
                alignment: Alignment.center,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isSelected ? item.activeIcon : item.icon,
                      size: 20,
                      color: fg,
                    ),
                    if (isSelected) ...[
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          item.label,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.clip,
                          style: textTheme.labelMedium?.copyWith(
                            color: fg,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
