import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Only a drag starting on the lock can open the pocket screen.
class PocketUnlock extends StatefulWidget {
  const PocketUnlock({super.key, required this.tr, required this.onUnlocked});

  final bool tr;
  final VoidCallback onUnlocked;

  @override
  State<PocketUnlock> createState() => _PocketUnlockState();
}

class _PocketUnlockState extends State<PocketUnlock>
    with SingleTickerProviderStateMixin {
  static const _diameter = 56.0;
  static const _inset = 6.0;
  static const _threshold = .86;
  late final AnimationController _position = AnimationController(vsync: this);
  bool _opening = false;
  bool _cancelled = false;
  double _startX = 0;

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }

  void _drag(DragUpdateDetails details, double travel) {
    final before = _position.value;
    final next = (details.globalPosition.dx - _startX) / travel;
    _position.value = next.clamp(0.0, 1.0);
    if (before < _threshold && next >= _threshold) {
      HapticFeedback.selectionClick();
    }
  }

  void _reset() {
    _position.animateBack(0,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic);
  }

  Future<void> _open() async {
    if (_opening) return;
    setState(() => _opening = true);
    await _position.animateTo(1,
        duration: const Duration(milliseconds: 130), curve: Curves.easeOut);
    if (mounted) widget.onUnlocked();
  }

  @override
  Widget build(BuildContext context) {
    final prompt = widget.tr ? 'Kilidi açmak için kaydır' : 'Slide to unlock';
    return Semantics(
      button: true,
      label: widget.tr ? 'Cep kilidini aç' : 'Unlock pocket mode',
      onTap: _open,
      excludeSemantics: true,
      child: SizedBox(
        height: _diameter + 2 * _inset,
        child: LayoutBuilder(builder: (context, constraints) {
          final travel = constraints.maxWidth - _diameter - 2 * _inset;
          if (travel <= 0) return const SizedBox.shrink();
          return AnimatedBuilder(
            animation: _position,
            builder: (context, _) {
              final t = _position.value;
              final ready = t >= _threshold;
              return Stack(
                alignment: Alignment.center,
                children: [
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(40),
                        gradient: const LinearGradient(colors: [
                          Color(0xff10392f),
                          Color(0xff0e1c19),
                          Color(0xff10261f)
                        ]),
                        border: Border.all(
                          color: Color.lerp(const Color(0xff285846),
                              const Color(0xff55eab2), t)!,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 1,
                    top: 1,
                    bottom: 1,
                    width: _diameter + 2 * _inset - 2 + t * travel,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color:
                            const Color(0xff25e7a3).withValues(alpha: t * .23),
                        borderRadius: BorderRadius.circular(40),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 72,
                    right: 62,
                    child: Opacity(
                      opacity: (1 - t * 3.8).clamp(0.0, 1.0),
                      child: _TrackLabel(prompt),
                    ),
                  ),
                  Positioned(
                    right: 18,
                    child: Opacity(
                      opacity: (1 - t * 1.5).clamp(0.0, 1.0),
                      child: const _Arrows(),
                    ),
                  ),
                  if (ready)
                    Positioned(
                      left: 22,
                      right: 72 + travel * (1 - t),
                      child: _TrackLabel(
                          widget.tr ? 'Açmak için bırak' : 'Release to unlock'),
                    ),
                  Positioned(
                    // Keep the active recognizer mounted when the release hint appears.
                    key: const ValueKey('pocket-handle-position'),
                    left: _inset + t * travel,
                    child: IgnorePointer(
                      ignoring: _opening || _position.isAnimating,
                      child: Listener(
                        onPointerCancel: (_) => _cancelled = true,
                        child: GestureDetector(
                            key: const ValueKey('pocket-unlock-thumb'),
                            behavior: HitTestBehavior.opaque,
                            dragStartBehavior: DragStartBehavior.down,
                            onHorizontalDragStart: (d) {
                              _cancelled = false;
                              _startX = d.globalPosition.dx;
                            },
                            onHorizontalDragUpdate: (d) => _drag(d, travel),
                            onHorizontalDragCancel: _reset,
                            onHorizontalDragEnd: (_) {
                              if (!_cancelled &&
                                  _position.value >= _threshold) {
                                _open();
                              } else {
                                _reset();
                              }
                            },
                            child: Container(
                              width: _diameter,
                              height: _diameter,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: const LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    Color(0xff87fbd1),
                                    Color(0xff23d89c)
                                  ],
                                ),
                                border:
                                    Border.all(color: const Color(0x80c5ffea)),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xff22eaa4)
                                        .withValues(alpha: .2 + .16 * t),
                                    blurRadius: 15,
                                  ),
                                ],
                              ),
                              child: Icon(
                                  ready
                                      ? Icons.lock_open_rounded
                                      : Icons.lock_outline_rounded,
                                  color: const Color(0xff052c21),
                                  size: 25),
                            )),
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        }),
      ),
    );
  }
}

class _TrackLabel extends StatelessWidget {
  const _TrackLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(text,
          maxLines: 1,
          style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: Color(0xffe5fff5),
              letterSpacing: .1)),
    );
  }
}

class _Arrows extends StatelessWidget {
  const _Arrows();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 40,
      height: 22,
      child: Stack(children: [
        Positioned(
            left: 0,
            child: Icon(Icons.chevron_right_rounded,
                color: Color(0x5048edb4), size: 22)),
        Positioned(
            left: 9,
            child: Icon(Icons.chevron_right_rounded,
                color: Color(0x9948edb4), size: 22)),
        Positioned(
            left: 18,
            child: Icon(Icons.chevron_right_rounded,
                color: Color(0xff60f5bf), size: 22)),
      ]),
    );
  }
}
