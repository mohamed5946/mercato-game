import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/theme/mercato_theme.dart';
import '../domain/auction_state.dart';
import '../domain/match_simulator.dart';
import 'match_summary_screen.dart';

class LiveMatchScreen extends StatefulWidget {
  final AuctionState state;
  final MatchSimulationResult result;

  const LiveMatchScreen({
    super.key,
    required this.state,
    required this.result,
  });

  @override
  State<LiveMatchScreen> createState() => _LiveMatchScreenState();
}

class _LiveMatchScreenState extends State<LiveMatchScreen> {
  int _minute = 0;
  Timer? _timer;
  MatchEvent? _overlayEvent;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 140), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_minute >= 90) {
        t.cancel();
        return;
      }
      setState(() {
        _minute++;
        final hit = widget.result.events.where((e) => e.minute == _minute).toList();
        if (hit.isNotEmpty) {
          final ev = hit.last;
          if (ev.type == MatchEventType.goal ||
              ev.type == MatchEventType.yellowCard ||
              ev.type == MatchEventType.redCard ||
              ev.type == MatchEventType.injury ||
              ev.type == MatchEventType.fulltime) {
            _overlayEvent = ev;
            Future<void>.delayed(const Duration(milliseconds: 900), () {
              if (mounted && _overlayEvent == ev && ev.type != MatchEventType.fulltime) {
                setState(() => _overlayEvent = null);
              }
            });
          }
        }
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final visibleEvents = widget.result.events
        .where((e) => e.minute <= _minute)
        .toList()
        .reversed
        .toList();
    final homeScore = visibleEvents
        .where((e) => e.type == MatchEventType.goal && e.isHomeTeam)
        .length;
    final awayScore = visibleEvents
        .where((e) => e.type == MatchEventType.goal && !e.isHomeTeam)
        .length;

    final starters = widget.state.playerSquad.starters
        .where((s) => s.occupant != null)
        .map((s) => s.occupant!.player)
        .toList();

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('أضواء الملعب مضاءة'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Stack(
            children: [
              ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      gradient: const LinearGradient(
                        colors: [Color(0xFF451A1A), Color(0xFF0E2A3B)],
                      ),
                      border: Border.all(color: MercatoColors.borderSubtle),
                    ),
                    child: Column(
                      children: [
                        Text(
                          _minute >= 90 ? 'نهاية المباراة' : "مباشر • $_minute'",
                          style: const TextStyle(
                            color: MercatoColors.gold,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            Text(
                              widget.state.opponentName,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            Text(
                              '$awayScore : $homeScore',
                              style: const TextStyle(
                                fontSize: 32,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              widget.state.playerName,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        LinearProgressIndicator(
                          value: _minute / 90.0,
                          minHeight: 6,
                          borderRadius: BorderRadius.circular(8),
                          color: MercatoColors.pitchBright,
                          backgroundColor: Colors.white12,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'لحظات مباشرة',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                  ),
                  const SizedBox(height: 8),
                  ...visibleEvents.take(8).map(
                        (e) => Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: MercatoColors.bgCard,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              Text(
                                "${e.minute}'",
                                style: const TextStyle(
                                  color: MercatoColors.gold,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  e.descriptionAr,
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  const SizedBox(height: 14),
                  const Text(
                    'الطاقة',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                  ),
                  const SizedBox(height: 8),
                  ...starters.take(8).map((p) {
                    final stamina = (100 - (_minute * 0.28)).round().clamp(62, 100);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 110,
                            child: Text(
                              p.nameEn,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                          Expanded(
                            child: LinearProgressIndicator(
                              value: stamina / 100,
                              minHeight: 7,
                              borderRadius: BorderRadius.circular(6),
                              color: stamina > 75
                                  ? MercatoColors.pitchBright
                                  : MercatoColors.gold,
                              backgroundColor: Colors.white12,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '$stamina%',
                            style: const TextStyle(fontSize: 11),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
              if (_overlayEvent != null)
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
                    decoration: BoxDecoration(
                      color: switch (_overlayEvent!.type) {
                        MatchEventType.goal => _overlayEvent!.isHomeTeam
                            ? MercatoColors.pitchBright
                            : MercatoColors.danger,
                        MatchEventType.yellowCard => MercatoColors.gold,
                        _ => MercatoColors.gold,
                      },
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: const [
                        BoxShadow(color: Colors.black54, blurRadius: 24),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          switch (_overlayEvent!.type) {
                            MatchEventType.goal => _overlayEvent!.isHomeTeam
                                ? 'جوووول!'
                                : 'هدف للمنافس',
                            MatchEventType.yellowCard => 'بطاقة صفراء',
                            MatchEventType.redCard => 'بطاقة حمراء!',
                            MatchEventType.injury => 'إصابة',
                            _ => 'صافرة النهاية',
                          },
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            color: MercatoColors.bgDark,
                          ),
                        ),
                        if (_overlayEvent!.primaryPlayer.isNotEmpty)
                          Text(
                            "${_overlayEvent!.minute}' ${_overlayEvent!.primaryPlayer}",
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: MercatoColors.bgDark,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              if (_minute >= 90)
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 16,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: MercatoColors.pitchGreen,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: () {
                      Navigator.of(context).pushReplacement(
                        MaterialPageRoute<void>(
                          builder: (_) => MatchSummaryScreen(
                            state: widget.state,
                            result: widget.result,
                          ),
                        ),
                      );
                    },
                    child: const Text(
                      'عرض النتائج',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
