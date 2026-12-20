import 'package:flutter/material.dart';
import '../../../../core/models/player_item.dart';

/// Renders a Mercato player card using the exact approved dimensions in card-layout.json:
/// card_size: 768 x 1152
/// player: top=138, width=664, x_offset_from_center=+36 (bottom tucked behind ribbon)
/// power: font_size=108 at (100, 218) in frame color
/// position: font_size=52 at (108, 338) in frame color
/// ribbon: top=730, height=208 with English name centered
/// flag: 136 x 90 at top=900 inside FLGFRM-<tier>
class MercatoPlayerCard extends StatelessWidget {
  final PlayerItem player;
  final double width;
  final int? overrideOvr;

  const MercatoPlayerCard({
    super.key,
    required this.player,
    this.width = 180,
    this.overrideOvr,
  });

  static Color tierAccentColor(String tier) => switch (tier.toUpperCase()) {
        'LEG' => const Color(0xFFFFD86B),
        'CLE' => const Color(0xFF7DD3FC),
        'CPR' => const Color(0xFF60A5FA),
        'GLD' => const Color(0xFFF5C542),
        'SLV' => const Color(0xFFE2E8F0),
        'RET' => const Color(0xFFFDBA74),
        'R86' => const Color(0xFFC4B5FD),
        _ => const Color(0xFFF5C542),
      };

  @override
  Widget build(BuildContext context) {
    final s = width / 768.0;
    final height = 1152.0 * s;
    final accent = tierAccentColor(player.tier);
    final displayOvr = overrideOvr ?? player.ovr;

    // Player image rect: centered + 36px right offset -> left = (768 - 664)/2 + 36 = 88
    final playerLeft = 88.0 * s;
    final playerTop = 138.0 * s;
    final playerWidth = 664.0 * s;
    final ribbonTop = 730.0 * s;
    final ribbonHeight = 208.0 * s;
    final flagWidth = 136.0 * s;
    final flagHeight = 90.0 * s;
    final flagTop = 900.0 * s;

    return Directionality(
      textDirection: TextDirection.ltr,
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            // 1. Frame background
            Positioned.fill(
              child: Image.asset(
                player.frameAsset,
                fit: BoxFit.fill,
                errorBuilder: (_, __, ___) => Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF152036),
                    borderRadius: BorderRadius.circular(18 * s),
                    border: Border.all(color: accent, width: 4 * s),
                  ),
                ),
              ),
            ),

            // 2. Player portrait (clipped at ribbon so bottom tucks behind ribbon)
            Positioned(
              left: playerLeft,
              top: playerTop,
              width: playerWidth,
              height: (ribbonTop + 50 * s) - playerTop,
              child: ClipRect(
                child: Image.asset(
                  player.assetPath,
                  fit: BoxFit.contain,
                  alignment: Alignment.topCenter,
                  errorBuilder: (_, __, ___) => Icon(
                    Icons.person,
                    size: 280 * s,
                    color: Colors.white54,
                  ),
                ),
              ),
            ),

            // 3. Power & Position in frame color (no black box)
            Positioned(
              left: 100.0 * s,
              top: 218.0 * s,
              child: Text(
                '$displayOvr',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 108.0 * s,
                  height: 0.95,
                  fontWeight: FontWeight.w800,
                  color: accent,
                  shadows: [
                    Shadow(
                      color: Colors.black.withOpacity(0.75),
                      blurRadius: 10 * s,
                      offset: Offset(0, 3 * s),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 108.0 * s,
              top: 338.0 * s,
              child: Text(
                player.position,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 52.0 * s,
                  height: 1.0,
                  fontWeight: FontWeight.w800,
                  color: accent,
                  shadows: [
                    Shadow(
                      color: Colors.black.withOpacity(0.75),
                      blurRadius: 8 * s,
                      offset: Offset(0, 2 * s),
                    ),
                  ],
                ),
              ),
            ),

            // 4. Name Ribbon + English Name
            Positioned(
              left: 0,
              right: 0,
              top: ribbonTop,
              height: ribbonHeight,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned.fill(
                    child: Image.asset(
                      player.ribbonAsset,
                      fit: BoxFit.fill,
                      errorBuilder: (_, __, ___) => Container(
                        color: Colors.black87,
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 92 * s),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        player.nameEn.toUpperCase(),
                        maxLines: 1,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 56 * s,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          letterSpacing: 1.2 * s,
                          shadows: [
                            Shadow(
                              color: Colors.black.withOpacity(0.85),
                              blurRadius: 6 * s,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // 5. Country Flag inside Flag Frame under ribbon, clear of bottom star
            if (player.flagAsset.isNotEmpty)
              Positioned(
                top: flagTop,
                left: (width - flagWidth) / 2,
                width: flagWidth,
                height: flagHeight,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Padding(
                      padding: EdgeInsets.all(8 * s),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10 * s),
                        child: Image.asset(
                          player.flagAsset,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                        ),
                      ),
                    ),
                    Image.asset(
                      player.flagFrameAsset,
                      fit: BoxFit.fill,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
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

/// Hidden player card (FRM-HIDDEN.webp) shown spinning on AUC-PLATFORM before reveal.
class MercatoHiddenCard extends StatelessWidget {
  final double width;

  const MercatoHiddenCard({super.key, this.width = 180});

  @override
  Widget build(BuildContext context) {
    final height = width * (1152.0 / 768.0);
    return SizedBox(
      width: width,
      height: height,
      child: Image.asset(
        'assets/images/frames/FRM-HIDDEN.webp',
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => Container(
          decoration: BoxDecoration(
            color: const Color(0xFF0E1B33),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFF38BDF8), width: 2),
          ),
          alignment: Alignment.center,
          child: const Text(
            '?',
            style: TextStyle(
              fontSize: 64,
              fontWeight: FontWeight.w800,
              color: Color(0xFF38BDF8),
            ),
          ),
        ),
      ),
    );
  }
}
