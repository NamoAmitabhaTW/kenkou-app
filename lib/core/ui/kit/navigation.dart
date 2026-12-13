import 'package:flutter/material.dart';

import '../adaptive_layout.dart';
import '../app_theme.dart';
import '../pingan_image.dart';
import 'common_widgets.dart';

class NavItem {
  const NavItem({required this.icon, required this.selectedIcon, required this.label});

  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

class AppShellScope extends InheritedWidget {
  const AppShellScope({
    super.key,
    required this.openFamilySettings,
    required this.showRecords,
    required this.familyInRail,
    required super.child,
  });

  final VoidCallback openFamilySettings;
  final VoidCallback showRecords;

  final bool familyInRail;

  static AppShellScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppShellScope>();

  @override
  bool updateShouldNotify(AppShellScope oldWidget) =>
      familyInRail != oldWidget.familyInRail;
}

class FamilySettingsButton extends StatelessWidget {
  const FamilySettingsButton({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppShellScope.maybeOf(context);
    if (scope == null || scope.familyInRail) return const SizedBox.shrink();
    final scale = ScreenLayout.of(context).scale;
    return Semantics(
      button: true,
      label: '設定',
      child: Material(
        color: kSurface,
        shape: StadiumBorder(side: BorderSide(color: kBorder, width: 1.5 * scale)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: scope.openFamilySettings,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: 48 * scale),
            child: Padding(
              padding: EdgeInsets.fromLTRB(12 * scale, 4 * scale, 16 * scale, 4 * scale),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.people_outline, size: 22 * scale, color: kInkSoft),
                  SizedBox(width: 6 * scale),
                  const Text('設定',
                      style: TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w800, color: kInkSoft)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

const kSideRailMinWidth = 600.0;

class AppRail extends StatelessWidget {
  const AppRail({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelect,
    required this.onFamily,
    this.familySelected = false,
  });

  final List<NavItem> items;
  final int selected;
  final ValueChanged<int> onSelect;
  final VoidCallback onFamily;
  final bool familySelected;

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    final safeVertical = MediaQuery.paddingOf(context).vertical;
    final brandTextHeight = MediaQuery.textScalerOf(context).scale(14) * 1.2 * 2 + 4;
    return LayoutBuilder(builder: (context, box) {
      final height = box.maxHeight - safeVertical;
      final tallItems = 36 * scale + items.length * 96 * scale + 86 * scale * 0.88;
      final brandHeight = 74 * scale + brandTextHeight;
      final roomy = height >= tallItems;
      final showBrand = roomy && height >= tallItems + brandHeight;
      final itemHeight = roomy ? 86.0 * scale : 64.0 * scale;
      final width = roomy ? 106.0 * scale : 92.0;
      return Container(
        width: width,
        decoration: const BoxDecoration(
          color: Color(0xFFFBF8F2),
          border: Border(right: BorderSide(color: kBorder)),
        ),
        child: SafeArea(
          right: false,
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: (roomy ? 18 : 8) * scale),
            child: Column(
              children: [
                if (showBrand) ...[
                  PinganFace(size: 56 * scale, look: PinganLook.wave),
                  SizedBox(height: 4 * scale),
                  const Text('健口\n動一動',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                          color: kBrandGreen,
                          height: 1.2)),
                  SizedBox(height: 14 * scale),
                ],
                for (var i = 0; i < items.length; i++) ...[
                  _RailItem(
                    item: items[i],
                    selected: i == selected && !familySelected,
                    height: itemHeight,
                    width: width - 18 * scale,
                    onTap: () => onSelect(i),
                  ),
                  SizedBox(height: (roomy ? 10 : 4) * scale),
                ],
                const Spacer(),
                _RailItem(
                  item: const NavItem(
                      icon: Icons.people_outline,
                      selectedIcon: Icons.people,
                      label: '設定'),
                  selected: familySelected,
                  height: itemHeight * 0.88,
                  width: width - 18 * scale,
                  onTap: onFamily,
                  outlined: true,
                ),
              ],
            ),
          ),
        ),
      );
    });
  }
}

class _RailItem extends StatelessWidget {
  const _RailItem({
    required this.item,
    required this.selected,
    required this.height,
    required this.width,
    required this.onTap,
    this.outlined = false,
  });

  final NavItem item;
  final bool selected;
  final double height;
  final double width;
  final VoidCallback onTap;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final scale = ScreenLayout.of(context).scale;
    final foreground = selected ? Colors.white : (outlined ? kInkSoft : kInkSoft);
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? kBrandGreen : (outlined ? kSurface : Colors.transparent),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20 * scale),
          side: outlined && !selected
              ? BorderSide(color: kBorder, width: 1.5 * scale)
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: width,
            height: height,
            child: Padding(
              padding: EdgeInsets.all(4 * scale),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(selected ? item.selectedIcon : item.icon,
                        size: 30 * scale, color: foreground),
                    SizedBox(height: 4 * scale),
                    Text(item.label,
                        style: TextStyle(
                            fontSize: outlined ? 15 : 18,
                            fontWeight: FontWeight.w800,
                            color: foreground)),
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

class AppBottomBar extends StatelessWidget {
  const AppBottomBar({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelect,
  });

  final List<NavItem> items;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Color(0xFFFBF8F2),
        border: Border(top: BorderSide(color: kBorder)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 72,
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: Semantics(
                    selected: i == selected,
                    button: true,
                    child: InkWell(
                      onTap: () => onSelect(i),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 60,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: i == selected ? kBrandGreen : Colors.transparent,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Icon(
                                    i == selected ? items[i].selectedIcon : items[i].icon,
                                    size: 24,
                                    color: i == selected ? Colors.white : kInkSoft),
                              ),
                              const SizedBox(height: 4),
                              Text(items[i].label,
                                  style: TextStyle(
                                      fontSize: 16,
                                      fontWeight:
                                          i == selected ? FontWeight.w900 : FontWeight.w700,
                                      color: i == selected ? kBrandGreen : kInkSoft)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
