import 'package:flutter/material.dart';
import '../../../core/theme/mercato_theme.dart';
import '../domain/auction_card.dart';

void showHowToPlaySheet(BuildContext context) {
  final cards = AuctionCard.allActionTemplates();
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: MercatoColors.bgCard,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.94,
      builder: (_, scrollCtrl) => ListView(
        controller: scrollCtrl,
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'إزاي تلعب مزاد المليار؟',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: MercatoColors.gold,
            ),
          ),
          const SizedBox(height: 12),
          _ruleTile(
            '1. تكوين الفريق (20 جولة)',
            'كوّن فريقك من 11 أساسي (4-3-3) + 7 احتياطي في الجولات 1-18، ثم الجولة 19 للمدربين والجولة 20 للأندية.',
          ),
          _ruleTile(
            '2. الميزانية والإفلاس',
            'كل لاعب يبدأ بـ 1,000M. الفائز بالمزاد ياخد اللاعب الظاهر ويدفع السعر، والخاسر ياخد اللاعب الخفي (?) ويدفع نص السعر مقرب لأسفل.',
          ),
          _ruleTile(
            '3. قوة الفريق والمحاكاة',
            'الأساسي بيتحسب بنسبة 100% والاحتياطي 50% + بونص الكيمياء والمدرب والنادي. كل فريق بيعمل لحد 3 تبديلات تلقائية أثناء الـ 90 دقيقة.',
          ),
          const SizedBox(height: 14),
          const Text(
            'كروت الأكشن (16 كارت)',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: MercatoColors.gold,
            ),
          ),
          const SizedBox(height: 8),
          ...cards.map(
            (c) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: MercatoColors.bgElevated,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: MercatoColors.borderSubtle),
              ),
              child: Row(
                children: [
                  const Icon(Icons.style, color: MercatoColors.gold, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.titleAr,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: MercatoColors.gold,
                          ),
                        ),
                        Text(
                          c.descriptionAr,
                          style: const TextStyle(
                            fontSize: 12,
                            color: MercatoColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: MercatoColors.pitchGreen,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('تمام', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    ),
  );
}

Widget _ruleTile(String title, String body) {
  return Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: MercatoColors.bgElevated,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(
          body,
          style: const TextStyle(
            color: MercatoColors.textSecondary,
            fontSize: 13,
          ),
        ),
      ],
    ),
  );
}
