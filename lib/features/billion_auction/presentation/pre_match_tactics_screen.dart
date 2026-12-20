import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/theme/mercato_theme.dart';
import '../domain/auction_card.dart';
import '../domain/auction_engine.dart';
import '../domain/auction_state.dart';
import '../domain/match_simulator.dart';
import 'live_match_screen.dart';
import 'widgets/mercato_player_card.dart';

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
  AuctionCard? _activeSwapCard; // Opens horizontal same-line picker bar

  @override
  void initState() {
    super.initState();
    _state = widget.initialState;
    _suggested = MatchSimulator.suggestTactic(_state.playerSquad, _state.opponentSquad);
    _selected = _suggested;
  }

  void _applyManualSwap(String targetSlotId) {
    final card = _activeSwapCard;
    if (card == null) return;
    setState(() {
      _state = widget.engine.useLegendCard(_state, card.id, targetSlotId);
      _activeSwapCard = null;
    });
  }

  Future<void> _usePreSimActionCard(AuctionCard card) async {
    if (card.type == ActionCardType.stealProtect) {
      await _openStealProtectDialog(card);
      return;
    }
    setState(() {
      _state = widget.engine.useActionCard(_state, card.id);
    });
  }

  Future<void> _openStealProtectDialog(AuctionCard card) async {
    final oppSlots =
        _state.opponentSquad.allSlots.where((s) => !s.isEmpty).toList();
    if (oppSlots.isEmpty) return;

    int secondsLeft = widget.engine.stealProtectSecondsPerPlayer; // 15s per player
    String selectedOppSlotId = oppSlots.first.id;
    Timer? dlgTimer;

    final picked = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          dlgTimer ??= Timer.periodic(const Duration(seconds: 1), (t) {
            if (secondsLeft <= 1) {
              t.cancel();
              if (Navigator.of(ctx).canPop()) Navigator.of(ctx).pop(null);
            } else {
              setDlgState(() => secondsLeft--);
            }
          });
          return AlertDialog(
            backgroundColor: MercatoColors.bgCard,
            title: Text('السرقة والحماية • $secondsLeft ثانية'),
            content: SizedBox(
              width: 320,
              height: 240,
              child: ListView.builder(
                itemCount: oppSlots.length,
                itemBuilder: (_, i) {
                  final s = oppSlots[i];
                  final p = s.occupant!.player;
                  final chosen = s.id == selectedOppSlotId;
                  return ListTile(
                    dense: true,
                    selected: chosen,
                    selectedTileColor: MercatoColors.gold.withOpacity(0.16),
                    title: Text('${p.nameEn} (${p.position})'),
                    subtitle: Text('الباور: ${s.occupant!.effectiveOvr}'),
                    onTap: () => setDlgState(() => selectedOppSlotId = s.id),
                  );
                },
              ),
            ),
            actions: [
              FilledButton(
                onPressed: () {
                  dlgTimer?.cancel();
                  Navigator.of(ctx).pop(selectedOppSlotId);
                },
                child: const Text('تأكيد السرقة'),
              ),
            ],
          );
        },
      ),
    );
    dlgTimer?.cancel();
    if (!mounted) return;
    if (picked == null) {
      setState(() {
        _state = widget.engine.consumeCardWithoutEffect(
          _state,
          card.id,
          banner: 'انتهت الـ 15 ثانية لكارت السرقة والحماية.',
        );
      });
      return;
    }
    setState(() {
      _state = widget.engine.useActionCard(
        _state,
        card.id,
        opponentSlotId: picked,
      );
    });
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
    final swapCards = _state.playerCards
        .where((c) => c.type == ActionCardType.legendPlayer && !c.used)
        .toList();
    final preSimActionCards = _state.playerCards
        .where((c) =>
            !c.used &&
            (c.timing == CardTiming.beforeSimulation ||
                c.timing == CardTiming.afterOrPreSim ||
                c.timing == CardTiming.duringOrAfterOrPreSim) &&
            c.type != ActionCardType.legendPlayer)
        .toList();

    final sameLineCandidates = _activeSwapCard?.legendPlayer == null
        ? const []
        : _state.playerSquad.filledSlotsInLine(_activeSwapCard!.legendPlayer!.group);

    return Scaffold(
      appBar: AppBar(title: const Text('أسلوب اللعب وكروت التبديل')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
            children: [
              if (_state.lastEventBanner != null) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: MercatoColors.bgCard,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: MercatoColors.gold.withOpacity(0.5)),
                  ),
                  child: Text(
                    _state.lastEventBanner!,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
              if (preSimActionCards.isNotEmpty) ...[
                const Text(
                  'كروت قبل المحاكاة (POW):',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: MercatoColors.gold,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: preSimActionCards
                      .map(
                        (c) => ActionChip(
                          avatar: const Icon(Icons.auto_awesome,
                              size: 16, color: MercatoColors.gold),
                          label: Text(c.titleAr),
                          onPressed: () => _usePreSimActionCard(c),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 14),
              ],
              if (swapCards.isNotEmpty) ...[
                const Text(
                  'كروت التبديل (اضغط لاختيار اللاعب اللي يتبدل مكانه):',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: MercatoColors.gold,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: swapCards.map((c) {
                    final selected = _activeSwapCard?.id == c.id;
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: InkWell(
                          onTap: () => setState(() => _activeSwapCard = c),
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: selected
                                  ? MercatoColors.gold.withOpacity(0.18)
                                  : MercatoColors.bgCard,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: selected
                                    ? MercatoColors.gold
                                    : MercatoColors.borderSubtle,
                                width: selected ? 2 : 1,
                              ),
                            ),
                            child: Column(
                              children: [
                                MercatoPlayerCard(
                                  player: c.legendPlayer!,
                                  width: 110,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  selected ? 'اختر لاعب من الشريط تحت' : 'اضغط للتبديل',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: MercatoColors.gold,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                // Mandatory horizontal scrollable bar of ALL same-line players (Starters + Bench)
                if (_activeSwapCard != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: MercatoColors.bgCard,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: MercatoColors.gold),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'اختر اللاعب اللي هتبدله بـ ${_activeSwapCard!.legendPlayer!.nameEn} (الأساسي والاحتياطي في نفس الخط):',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: MercatoColors.gold,
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 175,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: sameLineCandidates.length,
                            separatorBuilder: (_, __) => const SizedBox(width: 10),
                            itemBuilder: (context, idx) {
                              final slot = sameLineCandidates[idx];
                              final occ = slot.occupant!;
                              return InkWell(
                                onTap: () => _applyManualSwap(slot.id),
                                borderRadius: BorderRadius.circular(12),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    MercatoPlayerCard(
                                      player: occ.player,
                                      width: 94,
                                      overrideOvr: occ.effectiveOvr,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${slot.label} • ${slot.isStarter ? 'أساسي' : 'احتياطي'}',
                                      style: const TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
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
          color: selected
              ? MercatoColors.pitchGreen.withOpacity(0.22)
              : MercatoColors.bgCard,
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
