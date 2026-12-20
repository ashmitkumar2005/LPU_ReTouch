import 'package:flutter/material.dart';
import '../core/theme/design_tokens.dart';

// ════════════════════════════════════════════════════════════════════════════
//  AnimatedListItem — LPU Touch
//  Staggered fade + slide-up entry animation for list children.
// ════════════════════════════════════════════════════════════════════════════

class AnimatedListItem extends StatefulWidget {
  final Widget child;
  final int index;
  final Duration delay;

  const AnimatedListItem({
    super.key,
    required this.child,
    required this.index,
    this.delay = const Duration(milliseconds: 50),
  });

  @override
  State<AnimatedListItem> createState() => _AnimatedListItemState();
}

class _AnimatedListItemState extends State<AnimatedListItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: AppDurations.medium,
    );

    _opacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic),
    );

    // Staggered start: each item delays by (index * delay)
    Future.delayed(widget.delay * widget.index, () {
      if (mounted) _ctrl.forward();
    });

    // Once the entry animation finishes, drop the FadeTransition entirely.
    // Keeping a permanently-completed Fade/Scale wrapper in the tree forces
    // extra compositing layers around every (often very heavy) child.
    _ctrl.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted && !_done) {
        setState(() => _done = true);
      }
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_done) return widget.child;
    return FadeTransition(
      opacity: _opacity,
      child: widget.child,
    );
  }
}
