import 'package:flutter/material.dart';
import '../../core/widgets/mercato_checkbox_tile.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _soundEffects = true;
  bool _auctionMusic = true;
  bool _fastSimulation = false;
  bool _showCardHints = true;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 110),
            children: [
              const Text(
                'الإعدادات',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 16),
              MercatoCheckboxTile(
                title: 'المؤثرات الصوتية',
                subtitle: 'أصوات المزايدة والأهداف وصافرة الحكم',
                value: _soundEffects,
                onChanged: (v) => setState(() => _soundEffects = v),
              ),
              MercatoCheckboxTile(
                title: 'موسيقى الخلفية',
                subtitle: 'موسيقى طاولة المزاد أثناء اللعب',
                value: _auctionMusic,
                onChanged: (v) => setState(() => _auctionMusic = v),
              ),
              MercatoCheckboxTile(
                title: 'محاكاة سريعة للمباراة',
                subtitle: 'تسريع عرض الـ 90 دقيقة في نهاية مزاد المليار',
                value: _fastSimulation,
                onChanged: (v) => setState(() => _fastSimulation = v),
              ),
              MercatoCheckboxTile(
                title: 'تلميحات الكروت',
                subtitle: 'عرض شرح مختصر قبل استخدام أي كارت أكشن',
                value: _showCardHints,
                onChanged: (v) => setState(() => _showCardHints = v),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
