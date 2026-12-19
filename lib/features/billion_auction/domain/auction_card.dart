import '../../../core/models/player_item.dart';

enum CardTiming {
  duringRound,
  afterRound,
  beforeSimulation,
  duringOrAfterOrPreSim,
  afterOrPreSim,
}

enum ActionCardType {
  doubleBid,
  sabotage,
  discount,
  budgetRefund,
  goldenHidden,
  tax,
  wildCard,
  releaseClause,
  budget100m,
  freeze,
  swapBench,
  joker,
  stealProtect,
  hiddenReveal,
  reroll,
  secretBid,
  legendPlayer,
}

class AuctionCard {
  final String id;
  final ActionCardType type;
  final String titleAr;
  final String descriptionAr;
  final String? assetName;
  final CardTiming timing;
  final bool usableInManagerRound;
  final PlayerItem? legendPlayer;
  final bool used;

  const AuctionCard({
    required this.id,
    required this.type,
    required this.titleAr,
    required this.descriptionAr,
    this.assetName,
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
        assetName: assetName,
        timing: timing,
        usableInManagerRound: usableInManagerRound,
        legendPlayer: legendPlayer,
        used: true,
      );

  static List<AuctionCard> allActionTemplates() => const [
        AuctionCard(
          id: 'double_bid',
          type: ActionCardType.doubleBid,
          titleAr: 'Double Bid',
          descriptionAr: 'ضاعف السعر الحالي للاعب الخصم من الجولة دي.',
          assetName: 'double_bid',
          timing: CardTiming.afterRound,
        ),
        AuctionCard(
          id: 'sabotage',
          type: ActionCardType.sabotage,
          titleAr: 'Sabotage',
          descriptionAr: 'غيّر أحدث لاعب للخصم بلاعب أضعف في نفس المركز بفرق 4-8 نقاط.',
          assetName: 'sabotage',
          timing: CardTiming.afterRound,
        ),
        AuctionCard(
          id: 'discount',
          type: ActionCardType.discount,
          titleAr: 'Discount',
          descriptionAr: 'لف العجلة لاسترداد من 10% إلى 100% من السعر الحالي للاعبك.',
          assetName: 'discount',
          timing: CardTiming.afterRound,
          usableInManagerRound: true,
        ),
        AuctionCard(
          id: 'budget_refund',
          type: ActionCardType.budgetRefund,
          titleAr: 'Budget Refund',
          descriptionAr: 'استرد 50% من السعر الحالي للاعبك من الجولة دي.',
          assetName: 'budget_refund',
          timing: CardTiming.afterRound,
        ),
        AuctionCard(
          id: 'golden_hidden',
          type: ActionCardType.goldenHidden,
          titleAr: 'Golden Hidden',
          descriptionAr: 'بعد ظهور لاعبك الخفي، بدّله بلاعب أقوى من باقي لاعبي الجولة.',
          assetName: 'golden_hidden',
          timing: CardTiming.afterRound,
          usableInManagerRound: true,
        ),
        AuctionCard(
          id: 'tax',
          type: ActionCardType.tax,
          titleAr: 'Tax',
          descriptionAr: 'لف العجلة لإضافة من 10% إلى 100% على السعر الحالي للاعب الخصم.',
          assetName: 'tax',
          timing: CardTiming.afterRound,
          usableInManagerRound: true,
        ),
        AuctionCard(
          id: 'wild_card',
          type: ActionCardType.wildCard,
          titleAr: 'Wild Card',
          descriptionAr: 'ادفع 50 مليون لتبديل لاعب عندك بلاعب أقوى في نفس المركز بفرق 4-8 نقاط.',
          assetName: 'wild_card',
          timing: CardTiming.beforeSimulation,
        ),
        AuctionCard(
          id: 'release_clause',
          type: ActionCardType.releaseClause,
          titleAr: 'الشرط الجزائي',
          descriptionAr: 'احصل على عرض شراء فوري حسب فئة لاعب المزاد.',
          assetName: 'release_clause',
          timing: CardTiming.duringRound,
          usableInManagerRound: true,
        ),
        AuctionCard(
          id: 'budget_100m',
          type: ActionCardType.budget100m,
          titleAr: 'Budget 100M',
          descriptionAr: 'زود ميزانيتك 100 مليون، حتى لو هتزيد عن مليار.',
          assetName: 'budget_100m',
          timing: CardTiming.duringOrAfterOrPreSim,
        ),
        AuctionCard(
          id: 'freeze',
          type: ActionCardType.freeze,
          titleAr: 'Freeze',
          descriptionAr: 'أنهِ المزايدة واكسب لاعب المزاد بآخر سعر.',
          assetName: 'freeze',
          timing: CardTiming.duringRound,
        ),
        AuctionCard(
          id: 'swap_bench',
          type: ActionCardType.swapBench,
          titleAr: 'Swap Bench',
          descriptionAr: 'بدّل لاعب أساسي مع لاعب احتياطي داخل نفس المجموعة.',
          assetName: 'swap_bench',
          timing: CardTiming.afterOrPreSim,
        ),
        AuctionCard(
          id: 'joker',
          type: ActionCardType.joker,
          titleAr: 'Joker',
          descriptionAr: 'انسخ لاعب من فريق الخصم بدل لاعب عندك في نفس المركز.',
          assetName: 'joker',
          timing: CardTiming.afterOrPreSim,
        ),
        AuctionCard(
          id: 'steal_protect',
          type: ActionCardType.stealProtect,
          titleAr: 'كارت السرقة والحماية',
          descriptionAr: 'اختار لاعب من الخصم تسرقه والخصم يختار لاعب يحميه.',
          assetName: 'steal_protect',
          timing: CardTiming.beforeSimulation,
        ),
        AuctionCard(
          id: 'hidden_reveal',
          type: ActionCardType.hiddenReveal,
          titleAr: 'Hidden Reveal',
          descriptionAr: 'شوف كارت اللاعب الخفي كامل لوحدك طول باقي الجولة.',
          assetName: 'hidden_reveal',
          timing: CardTiming.duringRound,
          usableInManagerRound: true,
        ),
        AuctionCard(
          id: 'reroll',
          type: ActionCardType.reroll,
          titleAr: 'Reroll',
          descriptionAr: 'غيّر لاعب المزاد بلاعب أقوى في نفس المركز وتبدأ المزايدة من جديد.',
          assetName: 'reroll',
          timing: CardTiming.duringRound,
          usableInManagerRound: true,
        ),
        AuctionCard(
          id: 'secret_bid',
          type: ActionCardType.secretBid,
          titleAr: 'Secret Bid',
          descriptionAr: 'عرض سري نهائي خلال 15 ثانية؛ الأعلى يكسب.',
          assetName: 'secret_bid',
          timing: CardTiming.duringRound,
        ),
      ];
}
