import 'package:flutter/material.dart';
import '../theme/mercato_theme.dart';

class FloatingPillItem {
  final IconData icon;
  final String label;

  const FloatingPillItem({required this.icon, required this.label});
}

/// Floating pill bottom navigation with TRANSPARENT rounded-end corners
/// so the underlying screen shows cleanly through behind the pill.
class FloatingPillNav extends StatelessWidget {
  final int currentIndex;
  final List<FloatingPillItem> items;
  final ValueChanged<int> onTap;

  const FloatingPillNav({
    super.key,
    required this.currentIndex,
    required this.items,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(36),
              child: Container(
                height: 64,
                decoration: BoxDecoration(
                  color: MercatoColors.bgCard.withOpacity(0.92),
                  borderRadius: BorderRadius.circular(36),
                  border: Border.all(
                    color: MercatoColors.gold.withOpacity(0.28),
                    width: 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.45),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: List.generate(items.length, (i) {
                    final selected = i == currentIndex;
                    final item = items[i];
                    return Expanded(
                      child: InkWell(
                        onTap: () => onTap(i),
                        borderRadius: BorderRadius.circular(30),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          margin: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? MercatoColors.gold.withOpacity(0.16)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(28),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                item.icon,
                                size: 22,
                                color: selected
                                    ? MercatoColors.gold
                                    : MercatoColors.textSecondary,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                item.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: selected
                                      ? MercatoColors.gold
                                      : MercatoColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
