import 'package:flutter/material.dart';
import '../../../core/theme/mercato_theme.dart';
import '../domain/auction_state.dart';
import '../domain/squad_slot.dart';

class SquadPlacementScreen extends StatelessWidget {
  final AuctionState state;

  const SquadPlacementScreen({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    final pending = state.pendingPlayerToPlace!;
    final availableIds = state.playerSquad
        .availableSlotsFor(pending.player.group)
        .map((s) => s.id)
        .toSet();

    return PopScope(
      canPop: false,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text('تشكيلتك • جولة ${state.round} / 18'),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: MercatoColors.bgCard,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: MercatoColors.gold),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 64,
                        height: 64,
                        child: Image.asset(
                          pending.player.assetPath,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => const Icon(
                            Icons.person,
                            size: 48,
                            color: MercatoColors.gold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'اختار مكان لاعبك الجديد:',
                              style: TextStyle(
                                color: MercatoColors.gold,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              '${pending.player.nameEn} (${pending.player.ovr} ${pending.player.position})',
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
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'التشكيل الأساسي (4-3-3 • 100%)',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
                const SizedBox(height: 8),
                _buildPitchGrid(context, state.playerSquad.starters, availableIds),
                const SizedBox(height: 16),
                const Text(
                  'الاحتياطي (7 لاعبين • 50%)',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: state.playerSquad.bench
                      .map((s) => _slotTile(context, s, availableIds.contains(s.id)))
                      .toList(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPitchGrid(
    BuildContext context,
    List<SquadSlot> starters,
    Set<String> availableIds,
  ) {
    final fwd = starters.where((s) => s.id.startsWith('s_lw') || s.id.startsWith('s_st') || s.id.startsWith('s_rw')).toList();
    final mid = starters.where((s) => s.id.startsWith('s_cm') || s.id.startsWith('s_cam')).toList();
    final def = starters.where((s) => s.id.startsWith('s_lb') || s.id.startsWith('s_cb') || s.id.startsWith('s_rb')).toList();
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
          _pitchRow(context, fwd, availableIds),
          const SizedBox(height: 10),
          _pitchRow(context, mid, availableIds),
          const SizedBox(height: 10),
          _pitchRow(context, def, availableIds),
          const SizedBox(height: 10),
          _pitchRow(context, gk, availableIds),
        ],
      ),
    );
  }

  Widget _pitchRow(
    BuildContext context,
    List<SquadSlot> slots,
    Set<String> availableIds,
  ) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: slots
          .map((s) => _slotTile(context, s, availableIds.contains(s.id)))
          .toList(),
    );
  }

  Widget _slotTile(BuildContext context, SquadSlot slot, bool selectable) {
    final occ = slot.occupant;
    return InkWell(
      onTap: selectable ? () => Navigator.of(context).pop(slot.id) : null,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 74,
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        decoration: BoxDecoration(
          color: selectable
              ? MercatoColors.gold.withOpacity(0.24)
              : MercatoColors.bgCard.withOpacity(0.85),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selectable
                ? MercatoColors.gold
                : (occ != null ? MercatoColors.pitchBright : MercatoColors.borderSubtle),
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
                color: selectable ? MercatoColors.gold : MercatoColors.textSecondary,
              ),
            ),
            const SizedBox(height: 4),
            if (occ == null)
              Icon(
                selectable ? Icons.add_circle_outline : Icons.person_outline,
                size: 24,
                color: selectable ? MercatoColors.gold : Colors.white30,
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
