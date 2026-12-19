import 'package:flutter/material.dart';
import '../theme/mercato_theme.dart';

/// Standing rule: every on/off control is a checkbox, never a toggle or switch.
class MercatoCheckboxTile extends StatelessWidget {
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const MercatoCheckboxTile({
    super.key,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: MercatoColors.bgCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: value
              ? MercatoColors.gold.withOpacity(0.5)
              : MercatoColors.borderSubtle,
        ),
      ),
      child: CheckboxListTile(
        value: value,
        onChanged: (v) => onChanged(v ?? false),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
        ),
        subtitle: subtitle == null
            ? null
            : Text(
                subtitle!,
                style: const TextStyle(
                  color: MercatoColors.textSecondary,
                  fontSize: 12,
                ),
              ),
        controlAffinity: ListTileControlAffinity.trailing,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      ),
    );
  }
}
