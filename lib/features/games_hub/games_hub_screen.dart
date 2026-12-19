import 'package:flutter/material.dart';
import '../../core/models/game_mode_descriptor.dart';
import '../../core/theme/mercato_theme.dart';
import '../../core/widgets/staggered_list_item.dart';
import 'game_mode_registry.dart';

class GamesHubScreen extends StatelessWidget {
  final GameModeRegistry registry;

  const GamesHubScreen({super.key, required this.registry});

  @override
  Widget build(BuildContext context) {
    final modes = registry.buildAllModes();
    final width = MediaQuery.sizeOf(context).width;
    final crossAxisCount = width >= 900 ? 4 : (width >= 600 ? 3 : 2);

    return Scaffold(
      appBar: AppBar(title: const Text('الألعاب')),
      body: GridView.builder(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: crossAxisCount,
          crossAxisSpacing: 14,
          mainAxisSpacing: 14,
          childAspectRatio: 0.82,
        ),
        itemCount: modes.length,
        itemBuilder: (context, index) {
          final mode = modes[index];
          return StaggeredListItem(
            index: index,
            itemKey: 'mode_${mode.id}',
            child: _GameModeCard(mode: mode),
          );
        },
      ),
    );
  }
}

class _GameModeCard extends StatelessWidget {
  final GameModeDescriptor mode;

  const _GameModeCard({required this.mode});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () {
        if (mode.isPlayableNow && mode.screenBuilder != null) {
          Navigator.of(context).push(
            MaterialPageRoute<void>(builder: mode.screenBuilder!),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('طور "${mode.titleAr}" مجدول في المرحلة الجاية.'),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      },
      child: Container(
        decoration: BoxDecoration(
          color: MercatoColors.bgCard,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: mode.isPlayableNow
                ? MercatoColors.gold.withOpacity(0.75)
                : MercatoColors.borderSubtle,
            width: mode.isPlayableNow ? 1.6 : 1,
          ),
        ),
        child: Column(
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(17),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Image.asset(
                        mode.imageAsset,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => const Icon(
                          Icons.sports_soccer,
                          size: 56,
                          color: MercatoColors.gold,
                        ),
                      ),
                    ),
                  ),
                  if (mode.isPlayableNow)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: MercatoColors.pitchGreen,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          'متاح الآن',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    )
                  else
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.lock_outline,
                          size: 16,
                          color: MercatoColors.gold,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              decoration: const BoxDecoration(
                color: MercatoColors.bgElevated,
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(17)),
              ),
              child: Column(
                children: [
                  Text(
                    mode.titleAr,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    mode.subtitleAr,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: MercatoColors.textSecondary,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
