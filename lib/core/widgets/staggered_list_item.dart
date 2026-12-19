import 'package:flutter/material.dart';

/// Staggered fade + slide on FIRST entry only.
/// Once visible, the item stays visible permanently when scrolling up or down.
class StaggeredListItem extends StatefulWidget {
  final int index;
  final Widget child;
  final String? itemKey;

  const StaggeredListItem({
    super.key,
    required this.index,
    required this.child,
    this.itemKey,
  });

  @override
  State<StaggeredListItem> createState() => _StaggeredListItemState();
}

class _StaggeredListItemState extends State<StaggeredListItem>
    with SingleTickerProviderStateMixin, AutomaticKeepAliveClientMixin {
  static final Set<String> _shownKeys = <String>{};

  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<Offset> _slide;
  late final bool _alreadyShown;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    final key = widget.itemKey ?? 'idx_${widget.index}';
    _alreadyShown = _shownKeys.contains(key);

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
    );
    _opacity = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.08),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));

    if (_alreadyShown) {
      _controller.value = 1.0;
    } else {
      _shownKeys.add(key);
      final delayMs = (widget.index.clamp(0, 10)) * 45;
      Future<void>.delayed(Duration(milliseconds: delayMs), () {
        if (mounted) _controller.forward();
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_alreadyShown) return widget.child;
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(position: _slide, child: widget.child),
    );
  }
}
