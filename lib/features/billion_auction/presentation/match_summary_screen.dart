import 'package:flutter/material.dart';
import '../../../core/theme/mercato_theme.dart';
import '../domain/auction_state.dart';
import '../domain/match_simulator.dart';

class MatchSummaryScreen extends StatelessWidget {
  final AuctionState state;
  final MatchSimulationResult result;

  const MatchSummaryScreen({
    super.key,
    required this.state,
    required this.result,
  });

  @override
  Widget build(BuildContext context) {
    final hp = result.homePower;
    final ap = result.awayPower;
    final st = result.stats;

    return Scaffold(
      appBar: AppBar(title: const Text('ملخص المباراة')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              // Score header
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: MercatoColors.bgCard,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: MercatoColors.gold.withOpacity(0.5)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    Text(state.opponentName, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(
                      '${result.awayGoals} - ${result.homeGoals}',
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        color: MercatoColors.gold,
                      ),
                    ),
                    Text(state.playerName, style: const TextStyle(fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              // Power breakdown
              _cardSection(
                title: 'حسبة الباور (PWR)',
                child: Column(
                  children: [
                    _pwrRow('فريقك', hp.finalPwr, hp.gkPwr, hp.defPwr, hp.midPwr, hp.fwdPwr, hp.chemistryBonus, MercatoColors.pitchBright),
                    const Divider(height: 18, color: MercatoColors.borderSubtle),
                    _pwrRow(state.opponentName, ap.finalPwr, ap.gkPwr, ap.defPwr, ap.midPwr, ap.fwdPwr, ap.chemistryBonus, MercatoColors.danger),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              // Line strengths
              _cardSection(
                title: 'قوة الخطوط (الأساسي 100% + الاحتياطي 50%)',
                child: Column(
                  children: [
                    _compareLine('الهجوم (أساسي)', hp.starterLines.attack, ap.starterLines.attack),
                    _compareLine('الوسط (أساسي)', hp.starterLines.midfield, ap.starterLines.midfield),
                    _compareLine('الدفاع (أساسي)', hp.starterLines.defense, ap.starterLines.defense),
                    _compareLine('الحراسة (أساسي)', hp.starterLines.goalkeeper, ap.starterLines.goalkeeper),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              // Stats
              _cardSection(
                title: 'إحصائيات المباراة',
                child: Column(
                  children: [
                    _statRow('الاستحواذ', '${st.homePossession}%', '${st.awayPossession}%'),
                    _statRow('التسديدات', '${st.homeShots}', '${st.awayShots}'),
                    _statRow('على المرمى', '${st.homeOnTarget}', '${st.awayOnTarget}'),
                    _statRow('الأهداف المتوقعة xG', '${st.homeXg}', '${st.awayXg}'),
                    _statRow('الركنيات', '${st.homeCorners}', '${st.awayCorners}'),
                    _statRow('الأخطاء', '${st.homeFouls}', '${st.awayFouls}'),
                  ],
                ),
              ),
              if (result.motm != null) ...[
                const SizedBox(height: 14),
                _cardSection(
                  title: 'رجل المباراة (MOTM)',
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.emoji_events, color: MercatoColors.gold, size: 34),
                    title: Text(
                      result.motm!.nameEn,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    subtitle: Text('${result.motm!.nameAr} • OVR ${result.motm!.ovr}'),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: MercatoColors.gold,
                  foregroundColor: MercatoColors.bgDark,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
                icon: const Icon(Icons.home_rounded),
                label: const Text(
                  'العودة للرئيسية',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cardSection({required String title, required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: MercatoColors.bgCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: MercatoColors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: MercatoColors.gold,
              fontWeight: FontWeight.w800,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }

  Widget _pwrRow(
    String label,
    double total,
    double gk,
    double def,
    double mid,
    double fwd,
    double chem,
    Color accent,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
            const Spacer(),
            Text(
              'PWR ${total.toStringAsFixed(2)}',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: accent),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'حارس ${gk.toStringAsFixed(1)} • دفاع ${def.toStringAsFixed(1)} • وسط ${mid.toStringAsFixed(1)} • هجوم ${fwd.toStringAsFixed(1)} • كيمياء +${chem.toStringAsFixed(2)}',
          style: const TextStyle(fontSize: 11, color: MercatoColors.textSecondary),
        ),
      ],
    );
  }

  Widget _compareLine(String label, int homeVal, int awayVal) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Text('$homeVal', style: const TextStyle(fontWeight: FontWeight.w800, color: MercatoColors.pitchBright)),
          Expanded(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: MercatoColors.textSecondary),
            ),
          ),
          Text('$awayVal', style: const TextStyle(fontWeight: FontWeight.w800, color: MercatoColors.danger)),
        ],
      ),
    );
  }

  Widget _statRow(String label, String homeVal, String awayVal) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(width: 52, child: Text(homeVal, style: const TextStyle(fontWeight: FontWeight.w700))),
          Expanded(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: MercatoColors.textSecondary),
            ),
          ),
          SizedBox(
            width: 52,
            child: Text(
              awayVal,
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
