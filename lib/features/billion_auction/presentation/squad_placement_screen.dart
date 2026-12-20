import 'package:flutter/material.dart';
import '../../../core/theme/mercato_theme.dart';
import '../domain/auction_state.dart';
import '../domain/squad_slot.dart';
import 'widgets/mercato_player_card.dart';

/// Interactive pitch placement enforcing Mohamed's binding rules:
/// - New player card shown at top; once placed in a valid slot it disappears from top
///   and enters its slot on the pitch.
/// - Strict line matching: a player can NEVER be placed in another line.
/// - Starter button/slots lock when that line is full in starters.
/// - Bench button/slots lock when that line is full on bench (2 FWD, 2 MID, 2 DEF, 1 GK).
class SquadPlacementScreen extends StatefulWidget {
  final AuctionState state;

  const SquadPlacementScreen({super.key, required this.state});

  @override
  State<SquadPlacementScreen> createState() => _SquadPlacementScreenState();
}

class _SquadPlacementScreenState extends State<SquadPlacementScreen> {
  late TeamSquad _previewSquad;
  bool _placed = false;

  @override
  void initState() {
    super.initState();
    _previewSquad = widget.state.playerSquad;
  }

  Future<void> _selectSlot(SquadSlot slot) async {
    if (_placed) return;
    final pending = widget.state.pendingPlayerToPlace!;
    setState(() {
      _placed = true;
      _previewSquad = _previewSquad.placeInSlot(slot.id, pending);
    });
    await Future<void>.delayed(const Duration(milliseconds: 520));
    if (mounted) Navigator.of(context).pop(slot.id);
  }

  @override
  Widget build(BuildContext context) {
    final pending = widget.state.pendingPlayerToPlace!;
    final group = pending.player.group;

    final starterSlots = _previewSquad.availableStarterSlotsFor(group);
    final benchSlots = _previewSquad.availableBenchSlotsFor(group);
    final starterLocked = starterSlots.isEmpty;
    final benchLocked = benchSlots.isEmpty;
    final validIds = {
      ...starterSlots.map((s) => s.id),
      ...benchSlots.map((s) => s.id),
    };

    return PopScope(
      canPop: false,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text('تشكيلتك • جولة ${widget.state.round} / 18'),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              children: [
                // Top card disappears as soon as placed on pitch
                if (!_placed) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: MercatoColors.bgCard,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: MercatoColors.gold),
                    ),
                    child: Row(
                      children: [
                        MercatoPlayerCard(
                          player: pending.player,
                          width: 92,
                          overrideOvr: pending.effectiveOvr,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'اختار مكان لاعبك الجديد:',
                                style: TextStyle(
                                  color: MercatoColors.gold,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${pending.player.nameAr} (${pending.player.position})',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                ),
                              ),
                              Text(
                                'اتخصم ${pending.paidPriceM}M',
                                style: const TextStyle(
                                  color: MercatoColors.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: FilledButton(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: MercatoColors.pitchGreen,
                                        disabledBackgroundColor: Colors.grey.shade800,
                                        padding: const EdgeInsets.symmetric(vertical: 10),
                                      ),
                                      onPressed: starterLocked
                                          ? null
                                          : () => _selectSlot(starterSlots.first),
                                      child: Text(
                                        starterLocked
                                            ? 'أساسي (مكتمل)'
                                            : 'أساسي (${starterSlots.length} متاح)',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: FilledButton(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: MercatoColors.goldDark,
                                        disabledBackgroundColor: Colors.grey.shade800,
                                        padding: const EdgeInsets.symmetric(vertical: 10),
                                      ),
                                      onPressed: benchLocked
                                          ? null
                                          : () => _selectSlot(benchSlots.first),
                                      child: Text(
                                        benchLocked
                                            ? 'احتياطي (مكتمل)'
                                            : 'احتياطي (${benchSlots.length} متاح)',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                const Text(
                  'التشكيل الأساسي (4-3-3 • 100%)',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
                const SizedBox(height: 8),
                _buildPitchGrid(_previewSquad.starters, validIds),
                const SizedBox(height: 14),
                const Text(
                  'الاحتياطي (2 هجوم • 2 وسط • 2 دفاع • 1 حراسة)',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _previewSquad.bench
                      .map((s) => _slotTile(s, !_placed && validIds.contains(s.id)))
                      .toList(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPitchGrid(List<SquadSlot> starters, Set<String> validIds) {
    final fwd = starters
        .where((s) =>
            s.id.startsWith('s_lw') ||
            s.id.startsWith('s_st') ||
            s.id.startsWith('s_rw'))
        .toList();
    final mid = starters
        .where((s) => s.id.startsWith('s_cm') || s.id.startsWith('s_cam'))
        .toList();
    final def = starters
        .where((s) =>
            s.id.startsWith('s_lb') ||
            s.id.startsWith('s_cb') ||
            s.id.startsWith('s_rb'))
        .toList();
    final gk = starters.where((s) => s.id == 's_gk').toList();

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF0E4429),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: MercatoColors.pitchBright.withOpacity(0.5)),
      ),
      child: Column(
        children: [
          _pitchRow(fwd, validIds),
          const SizedBox(height: 10),
          _pitchRow(mid, validIds),
          const SizedBox(height: 10),
          _pitchRow(def, validIds),
          const SizedBox(height: 10),
          _pitchRow(gk, validIds),
        ],
      ),
    );
  }

  Widget _pitchRow(List<SquadSlot> slots, Set<String> validIds) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: slots
          .map((s) => _slotTile(s, !_placed && validIds.contains(s.id)))
          .toList(),
    );
  }

  Widget _slotTile(SquadSlot slot, bool selectable) {
    final occ = slot.occupant;
    return InkWell(
      onTap: selectable ? () => _selectSlot(slot) : null,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 74,
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        decoration: BoxDecoration(
          color: selectable
              ? MercatoColors.gold.withOpacity(0.24)
              : MercatoColors.bgCard.withOpacity(0.88),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selectable
                ? MercatoColors.gold
                : (occ != null
                    ? MercatoColors.pitchBright
                    : MercatoColors.borderSubtle),
            width: selectable ? 2 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              slot.label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: selectable
                    ? MercatoColors.gold
                    : MercatoColors.textSecondary,
              ),
            ),
            const SizedBox(height: 4),
            if (occ == null)
              Icon(
                selectable ? Icons.add_circle_outline : Icons.lock_outline,
                size: 22,
                color: selectable ? MercatoColors.gold : Colors.white24,
              )
            else ...[
              Text(
                '${occ.effectiveOvr}',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  color: MercatoColors.gold,
                  fontSize: 14,
                ),
              ),
              Text(
                occ.player.nameEn,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 10),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
