import '../../../core/models/player_item.dart';

enum CardTiming {
  duringRound,
  afterRound,
  beforeSimulation,
  duringOrAfterOrPreSim,
  afterOrPreSim,
}

enum ActionCardType {
  budgetRefund,   // POW-01
  freeze,         // POW-02
  budget100m,     // POW-03
  discount,       // POW-04
  joker,          // POW-05
  wildCard,       // POW-06
  goldenHidden,   // POW-07
  stealProtect,   // POW-08
  hiddenReveal,   // POW-09
  releaseClause,  // POW-10
  swapBench,      // POW-11
  doubleBid,      // POW-12
  reroll,         // POW-13
  tax,            // POW-14
  secretBid,      // POW-15
  sabotage,       // POW-16
  legendPlayer,   // 2 swap player cards dealt per side
}

class AuctionCard {
  final String id; // POW-01..POW-16 or legend_<playerId>
  final ActionCardType type;
  final String titleAr;
  final String descriptionAr;
  final String? imageAsset;
  final CardTiming timing;
  final bool usableInManagerRound;
  final PlayerItem? legendPlayer;
  final bool used;

  const AuctionCard({
    required this.id,
    required this.type,
    required this.titleAr,
    required this.descriptionAr,
    this.imageAsset,
    required this.timing,
    this.usableInManagerRound = false,
    this.legendPlayer,
    this.used = false,
  });

  AuctionCard markUsed() => AuctionCard(
        id: id,
        type: type,
        titleAr: titleAr,
        descriptionAr: descriptionAr,
        imageAsset: imageAsset,
        timing: timing,
        usableInManagerRound: usableInManagerRound,
        legendPlayer: legendPlayer,
        used: true,
      );

  /// All 16 Mercato action cards mapped 1-to-1 to POW-01..POW-16 (no OVR or stars on action cards).
  static List<AuctionCard> allActionTemplates() => const [
        AuctionCard(
          id: 'POW-01',
          type: ActionCardType.budgetRefund,
          titleAr: 'Budget Refund',
          descriptionAr: 'استرد 50% من السعر الحالي للاعبك من الجولة دي.',
          imageAsset: 'assets/images/cards/POW-01.webp',
          timing: CardTiming.afterRound,
        ),
        AuctionCard(
          id: 'POW-02',
          type: ActionCardType.freeze,
          titleAr: 'Freeze',
          descriptionAr: 'أنهِ المزايدة واكسب لاعب المزاد بآخر سعر.',
          imageAsset: 'assets/images/cards/POW-02.webp',
          timing: CardTiming.duringRound,
        ),
        AuctionCard(
          id: 'POW-03',
          type: ActionCardType.budget100m,
          titleAr: 'Budget 100M',
          descriptionAr: 'زود ميزانيتك 100 مليون، حتى لو هتزيد عن مليار.',
          imageAsset: 'assets/images/cards/POW-03.webp',
          timing: CardTiming.duringOrAfterOrPreSim,
        ),
        AuctionCard(
          id: 'POW-04',
          type: ActionCardType.discount,
          titleAr: 'Discount',
          descriptionAr: 'لف العجلة لاسترداد من 10% إلى 100% من السعر الحالي للاعبك.',
          imageAsset: 'assets/images/cards/POW-04.webp',
          timing: CardTiming.afterRound,
          usableInManagerRound: true,
        ),
        AuctionCard(
          id: 'POW-05',
          type: ActionCardType.joker,
          titleAr: 'Joker',
          descriptionAr: 'انسخ لاعب من فريق الخصم بدل لاعب عندك في نفس المركز.',
          imageAsset: 'assets/images/cards/POW-05.webp',
          timing: CardTiming.afterOrPreSim,
        ),
        AuctionCard(
          id: 'POW-06',
          type: ActionCardType.wildCard,
          titleAr: 'Wild Card',
          descriptionAr: 'ادفع 50 مليون لتبديل لاعب عندك بلاعب أقوى في نفس المركز بفرق 4-8 نقاط.',
          imageAsset: 'assets/images/cards/POW-06.webp',
          timing: CardTiming.beforeSimulation,
        ),
        AuctionCard(
          id: 'POW-07',
          type: ActionCardType.goldenHidden,
          titleAr: 'Golden Hidden',
          descriptionAr: 'بعد ظهور لاعبك الخفي بدّله بلاعب أقوى في نفس المركز.',
          imageAsset: 'assets/images/cards/POW-07.webp',
          timing: CardTiming.afterRound,
        ),
        AuctionCard(
          id: 'POW-08',
          type: ActionCardType.stealProtect,
          titleAr: 'كارت السرقة والحماية',
          descriptionAr: 'اختار لاعب من الخصم تسرقه والخصم يختار لاعب يحميه (15 ثانية لكل لاعب).',
          imageAsset: 'assets/images/cards/POW-08.webp',
          timing: CardTiming.beforeSimulation,
        ),
        AuctionCard(
          id: 'POW-09',
          type: ActionCardType.hiddenReveal,
          titleAr: 'Hidden Reveal',
          descriptionAr: 'شوف كارت اللاعب الخفي كامل لوحدك طول باقي الجولة.',
          imageAsset: 'assets/images/cards/POW-09.webp',
          timing: CardTiming.duringRound,
          usableInManagerRound: true,
        ),
        AuctionCard(
          id: 'POW-10',
          type: ActionCardType.releaseClause,
          titleAr: 'الشرط الجزائي',
          descriptionAr: 'عرض شراء فوري حسب فئة لاعب المزاد أثناء دورك.',
          imageAsset: 'assets/images/cards/POW-10.webp',
          timing: CardTiming.duringRound,
          usableInManagerRound: true,
        ),
        AuctionCard(
          id: 'POW-11',
          type: ActionCardType.swapBench,
          titleAr: 'Swap Bench',
          descriptionAr: 'بدّل لاعب أساسي أو اتنين باحتياطيين داخل نفس المجموعة.',
          imageAsset: 'assets/images/cards/POW-11.webp',
          timing: CardTiming.afterOrPreSim,
        ),
        AuctionCard(
          id: 'POW-12',
          type: ActionCardType.doubleBid,
          titleAr: 'Double Bid',
          descriptionAr: 'ضاعف السعر الحالي للاعب الخصم من الجولة دي.',
          imageAsset: 'assets/images/cards/POW-12.webp',
          timing: CardTiming.afterRound,
        ),
        AuctionCard(
          id: 'POW-13',
          type: ActionCardType.reroll,
          titleAr: 'Reroll',
          descriptionAr: 'غيّر لاعب المزاد بلاعب أقوى في نفس المركز وتبدأ المزايدة من جديد.',
          imageAsset: 'assets/images/cards/POW-13.webp',
          timing: CardTiming.duringRound,
          usableInManagerRound: true,
        ),
        AuctionCard(
          id: 'POW-14',
          type: ActionCardType.tax,
          titleAr: 'Tax',
          descriptionAr: 'لف العجلة لإضافة من 10% إلى 100% على السعر الحالي للاعب الخصم.',
          imageAsset: 'assets/images/cards/POW-14.webp',
          timing: CardTiming.afterRound,
          usableInManagerRound: true,
        ),
        AuctionCard(
          id: 'POW-15',
          type: ActionCardType.secretBid,
          titleAr: 'Secret Bid',
          descriptionAr: 'عرض سري نهائي خلال 15 ثانية (ممكن 0M)؛ الأعلى يكسب والتعادل يعيد الاختيار.',
          imageAsset: 'assets/images/cards/POW-15.webp',
          timing: CardTiming.duringRound,
        ),
        AuctionCard(
          id: 'POW-16',
          type: ActionCardType.sabotage,
          titleAr: 'Sabotage',
          descriptionAr: 'غيّر أحدث لاعب للخصم بلاعب أضعف في نفس المركز بفرق 4-8 نقاط.',
          imageAsset: 'assets/images/cards/POW-16.webp',
          timing: CardTiming.afterRound,
        ),
      ];
}
