import 'package:flutter/material.dart';
import '../../../core/theme/mercato_theme.dart';
import '../domain/auction_card.dart';
import '../domain/auction_engine.dart';
import '../domain/auction_state.dart';
import '../domain/match_simulator.dart';
import 'live_match_screen.dart';

class PreMatchTacticsScreen extends StatefulWidget {
  final AuctionEngine engine;
  final AuctionState initialState;

  const PreMatchTacticsScreen({
    super.key,
    required this.engine,
    required this.initialState,
  });

  @override
  State<PreMatchTacticsScreen> createState() => _PreMatchTacticsScreenState();
}

class _PreMatchTacticsScreenState extends State<PreMatchTacticsScreen> {
  late AuctionState _state;
  late MatchTactic _suggested;
  late MatchTactic _selected;

  @override
  void initState() {
    super.initState();
    _state = widget.initialState;
    _suggested = MatchSimulator.suggestTactic(_state.playerSquad, _state.opponentSquad);
    _selected = _suggested;
  }

  Future<void> _useLegend(AuctionCard card) async {
    final legend = card.legendPlayer;
    if (legend == null || card.used) return;
    final compatible = _state.playerSquad.allSlots
        .where((s) => s.occupant != null && s.group == legend.group)
        .toList();
    final choices = compatible.isNotEmpty
        ? compatible
        : _state.playerSquad.starters.where((s) => s.occupant != null).toList();
    if (choices.isEmpty) return;

    final pickedSlotId = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: MercatoColors.bgCard,
      builder: (ctx) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'اختار لاعب لتبديله بالأسطورة ${legend.nameEn} (${legend.ovr})',
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              color: MercatoColors.gold,
            ),
          ),
          const SizedBox(height: 10),
          ...choices.map(
            (slot) => ListTile(
              title: Text('${slot.occupant!.player.nameEn} (${slot.occupant!.effectiveOvr})'),
              subtitle: Text('${slot.label} • ${slot.isStarter ? 'أساسي' : 'احتياطي'}'),
              trailing: const Icon(Icons.swap_horiz, color: MercatoColors.gold),
              onTap: () => Navigator.of(ctx).pop(slot.id),
            ),
          ),
        ],
      ),
    );

    if (pickedSlotId != null && mounted) {
      setState(() {
        _state = widget.engine.useLegendCard(_state, card.id, pickedSlotId);
      });
    }
  }

  void _startSimulation() {
    final aiTactic = MatchSimulator.suggestTactic(_state.opponentSquad, _state.playerSquad);
    final result = MatchSimulator.simulate(
      home: _state.playerSquad,
      away: _state.opponentSquad,
      homeTactic: _selected,
      awayTactic: aiTactic,
    );
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => LiveMatchScreen(
          state: _state,
          result: result,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final legendCards = _state.playerCards
        .where((c) => c.type == ActionCardType.legendPlayer && !c.used)
        .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('أسلوب اللعب وكروت قبل المحاكاة')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
            children: [
              if (legendCards.isNotEmpty) ...[
                const Text(
                  'كروت الأساطير المتاحة للتبديل قبل المباراة:',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: MercatoColors.gold,
                  ),
                ),
                const SizedBox(height: 8),
                ...legendCards.map(
                  (c) => Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                      color: MercatoColors.bgCard,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: MercatoColors.gold.withOpacity(0.6)),
                    ),
                    child: ListTile(
                      leading: const Icon(Icons.star, color: MercatoColors.gold),
                      title: Text(
                        '${c.legendPlayer!.nameEn} (${c.legendPlayer!.ovr} ${c.legendPlayer!.position})',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: const Text('اضغط لتبديل لاعب في تشكيلتك قبل المحاكاة'),
                      trailing: FilledButton(
                        onPressed: () => _useLegend(c),
                        child: const Text('استخدم'),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              const Text(
                'اختار أسلوب اللعب:',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 1.45,
                children: [
                  _tacticCard(
                    MatchTactic.balanced,
                    'متوازن',
                    'فرص وطاقة بشكل متوازن.',
                    Icons.balance_rounded,
                  ),
                  _tacticCard(
                    MatchTactic.defensive,
                    'دفاعي',
                    'فرص أقل للخصم وطاقة أوفر.',
                    Icons.shield_outlined,
                  ),
                  _tacticCard(
                    MatchTactic.attacking,
                    'هجومي',
                    'فرص أكثر مع مساحات وإرهاق أعلى.',
                    Icons.local_fire_department_outlined,
                  ),
                  _tacticCard(
                    MatchTactic.counter,
                    'مرتدات',
                    'استغل سرعتك ومساحات الخصم.',
                    Icons.bolt_rounded,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: MercatoColors.bgCard,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: MercatoColors.gold.withOpacity(0.4)),
                ),
                child: Text(
                  'مناسب لتشكيلتك: ${MatchSimulator.tacticNameAr(_suggested)} — اختيارك يغير الفرص والأجوان، والقوة المؤثرة هي اللي بتحسم النتيجة.',
                  style: const TextStyle(
                    fontSize: 12,
                    color: MercatoColors.gold,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: MercatoColors.info,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: _startSimulation,
                icon: const Icon(Icons.play_arrow_rounded, size: 26),
                label: const Text(
                  'بدء المحاكاة',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tacticCard(MatchTactic tactic, String title, String desc, IconData icon) {
    final selected = _selected == tactic;
    final isSuggested = _suggested == tactic;
    return InkWell(
      onTap: () => setState(() => _selected = tactic),
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? MercatoColors.pitchGreen.withOpacity(0.22) : MercatoColors.bgCard,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? MercatoColors.pitchBright : MercatoColors.borderSubtle,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: selected ? MercatoColors.pitchBright : MercatoColors.gold),
                const Spacer(),
                if (isSuggested)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: MercatoColors.gold.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'مقترح',
                      style: TextStyle(
                        fontSize: 10,
                        color: MercatoColors.gold,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
            const Spacer(),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            Text(
              desc,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: MercatoColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}
