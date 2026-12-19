import 'package:flutter/material.dart';

class GameModeDescriptor {
  final String id;
  final String titleAr;
  final String subtitleAr;
  final String imageAsset;
  final bool isPlayableNow;
  final int activePlayersHint;
  final WidgetBuilder? screenBuilder;

  const GameModeDescriptor({
    required this.id,
    required this.titleAr,
    required this.subtitleAr,
    required this.imageAsset,
    required this.isPlayableNow,
    this.activePlayersHint = 0,
    this.screenBuilder,
  });
}
