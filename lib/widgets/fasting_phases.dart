import 'package:material_ui/material_ui.dart';
import '../core/theme.dart';
import 'fasting_landscape.dart';

class FastingPhases extends StatefulWidget {
  const FastingPhases(
      {super.key,
      required this.seconds,
      required this.active,
      required this.visible,
      required this.tr});

  final int seconds;
  final bool active, visible, tr;

  static const _starts = [0, 4 * 3600, 12 * 3600, 16 * 3600];

  int get current =>
      _starts.lastIndexWhere((start) => seconds >= start).clamp(0, 3);

  // Each linked pair of icons spans its own time interval.
  double get timelineProgress {
    final i = current;
    if (i == _starts.length - 1) return 1;
    final within = (seconds - _starts[i]) / (_starts[i + 1] - _starts[i]);
    return (i + within.clamp(0, 1)) / (_starts.length - 1);
  }

  @override
  State<FastingPhases> createState() => _FastingPhasesState();
}

class _FastingPhasesState extends State<FastingPhases>
    with SingleTickerProviderStateMixin {
  static const _ranges = ['0–4', '4–12', '12–16', '16+'];
  static const _icons = [
    Icons.restaurant_rounded,
    Icons.bolt_rounded,
    Icons.local_fire_department_rounded,
    Icons.nights_stay_rounded
  ];
  static const _light = [
    Color(0xffa03b6c),
    Color(0xff00746b),
    Color(0xffb44c06),
    Color(0xff5745b5)
  ];
  static const _dark = [
    Color(0xffffa2ca),
    Color(0xff66e5d1),
    Color(0xffffb269),
    Color(0xffbfb1ff)
  ];

  late final AnimationController _motion =
      AnimationController(vsync: this, duration: const Duration(seconds: 12));
  int? _preview;
  double _swipe = 0;
  bool _reduce = false;
  bool get tr => widget.tr;
  bool get _idle => widget.seconds == 0 && !widget.active;
  int get _shown => _preview ?? widget.current;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.disableAnimationsOf(context);
    _syncMotion();
  }

  @override
  void didUpdateWidget(FastingPhases old) {
    super.didUpdateWidget(old);
    if (old.current != widget.current ||
        !widget.visible ||
        old.active != widget.active) {
      _preview = null;
    }
    _syncMotion();
  }

  void _syncMotion() {
    final run = widget.visible && !_reduce && (widget.active || _idle);
    if (run && !_motion.isAnimating) _motion.repeat();
    if (!run && _motion.isAnimating) _motion.stop();
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  void _select(int index) {
    if (index < 0 || index > 3) return;
    setState(() => _preview = index == widget.current ? null : index);
  }

  String _title(int i) => (tr
      ? const [
          'Sindirim',
          'Glikojen kullanımı',
          'Yağ kullanımı',
          'Uzayan açlık'
        ]
      : const ['Digestion', 'Glycogen use', 'Fat use', 'Extended fast'])[i];

  String _details(int i) => (tr
      ? const [
          'Son öğünün sindirimi sürerken vücut, besinlerden gelen enerjiyi kullanır.',
          'Karaciğer, kan şekerini dengelemek için depoladığı glikojeni kullanabilir.',
          'Zamanla enerjinin daha büyük bir bölümü yağlardan gelebilir. Bu süre kişiden kişiye değişir.',
          'Keton üretimi artabilir. Otofajinin ne zaman başladığı yalnızca süreye bakarak anlaşılamaz.',
        ]
      : const [
          'As your last meal is digested, your body uses energy from the food you ate.',
          'Your liver may use stored glycogen to help maintain blood glucose.',
          'Fat may supply more of your energy over time. The timing varies from person to person.',
          'Ketone production may increase. Elapsed time alone cannot tell when autophagy begins.',
        ])[i];

  String get _status {
    if (_preview != null) return tr ? 'Önizleme' : 'Preview';
    if (_idle) return tr ? 'Başlangıç' : 'Start';
    if (!widget.active) return tr ? 'Duraklatıldı' : 'Paused';
    return tr ? 'Şu an' : 'Now';
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    final description = Text(_details(shown),
        style: TextStyle(color: context.cInk2, fontSize: 12.5, height: 1.4));
    final duration =
        _reduce ? Duration.zero : const Duration(milliseconds: 460);
    return Container(
      decoration: BoxDecoration(
          color: context.cSurface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: context.cBorder)),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
            padding: const EdgeInsets.fromLTRB(16, 5, 10, 5),
            child: Row(children: [
              Expanded(
                  child: Text(tr ? 'Tahmini fazlar' : 'Estimated phases',
                      style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: context.cInk))),
              if (_preview != null)
                TextButton.icon(
                    onPressed: () => _select(widget.current),
                    icon: const Icon(Icons.undo_rounded, size: 16),
                    label: Text(tr ? 'Geri dön' : 'Return'))
              else
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.swipe_rounded, size: 17, color: context.cInk2),
                      const SizedBox(width: 6),
                      Text(tr ? 'Kaydır' : 'Swipe',
                          style: TextStyle(
                              color: context.cInk2,
                              fontSize: 12,
                              fontWeight: FontWeight.w600))
                    ]),
                  ),
                ),
            ])),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: GestureDetector(
              onHorizontalDragStart: (_) => _swipe = 0,
              onHorizontalDragUpdate: (d) => _swipe += d.delta.dx,
              onHorizontalDragEnd: (d) {
                final velocity = d.primaryVelocity ?? 0;
                final direction = _swipe.abs() >= 40
                    ? _swipe
                    : velocity.abs() > 180
                        ? velocity
                        : 0;
                if (direction != 0) _select(shown - direction.sign.toInt());
              },
              child: AnimatedSwitcher(
                duration: duration,
                switchInCurve: Curves.easeOut,
                switchOutCurve: Curves.easeIn,
                child: _scene(shown),
              ),
            ),
          ),
        ),
        Padding(
            padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
            child: Stack(children: [
              Positioned(
                  top: 23,
                  left: 0,
                  right: 0,
                  child: FractionallySizedBox(
                      widthFactor: .75,
                      child: Container(
                          height: 2,
                          color: context.cBorder,
                          alignment: Alignment.centerLeft,
                          child: TweenAnimationBuilder<double>(
                            duration: duration,
                            curve: Curves.easeOutCubic,
                            tween: Tween(end: widget.timelineProgress),
                            builder: (_, value, __) => FractionallySizedBox(
                                widthFactor: value,
                                child: ColoredBox(
                                    color: context.cEmerald,
                                    child: const SizedBox.expand())),
                          )))),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (var i = 0; i < 4; i++)
                  Expanded(child: _stop(context, i, duration)),
              ]),
            ])),
        Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 15),
            child: _reduce
                ? description
                : AnimatedSize(
                    duration: duration,
                    alignment: Alignment.topLeft,
                    child: description)),
      ]),
    );
  }

  Widget _scene(int shown) {
    return SizedBox(
      width: double.infinity,
      key: ValueKey('phase-scene-$shown'),
      child: Stack(alignment: Alignment.centerLeft, children: [
        Positioned.fill(
            child: RepaintBoundary(
          child: CustomPaint(painter: FastingLandscape(shown, _motion)),
        )),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 148),
          child: FractionallySizedBox(
            widthFactor: .66,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 4, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                      '${tr ? "FAZ" : "PHASE"} 0${shown + 1}   /   ${_ranges[shown]} ${tr ? "SA" : "H"}',
                      style: const TextStyle(
                          fontSize: 11.5,
                          letterSpacing: 1.1,
                          fontWeight: FontWeight.w700,
                          color: Color(0xfff7f1e9))),
                  const SizedBox(height: 6),
                  Text(_title(shown),
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          height: 1.12,
                          letterSpacing: -.45,
                          shadows: [
                            Shadow(color: Color(0x77000000), blurRadius: 6)
                          ])),
                  const SizedBox(height: 12),
                  _statusBadge(),
                ],
              ),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _statusBadge() {
    final live = widget.active && _preview == null;
    final icon = _preview != null
        ? Icons.visibility_outlined
        : _idle
            ? Icons.schedule_rounded
            : live
                ? Icons.circle
                : Icons.pause_rounded;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
          color: const Color(0x45000000),
          borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon,
            color: live ? const Color(0xff76f5ba) : Colors.white,
            size: live ? 8 : 14),
        const SizedBox(width: 6),
        Flexible(
            child: Text(_status,
                style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Colors.white))),
      ]),
    );
  }

  Widget _stop(BuildContext context, int i, Duration duration) {
    final selected = i == _shown;
    final done = i < widget.current;
    final current = widget.current == i && !_idle;
    final tint = (context.isDark ? _dark : _light)[i];
    final range = '${_ranges[i]} ${tr ? "sa" : "h"}';
    return Semantics(
      selected: selected,
      button: true,
      label:
          '${_title(i)}, $range${current ? (tr ? ", mevcut faz" : ", current phase") : ""}',
      excludeSemantics: true,
      onTap: () => _select(i),
      child: InkWell(
          borderRadius: BorderRadius.circular(15),
          onTap: () => _select(i),
          child: Column(children: [
            SizedBox(
                height: 48,
                width: 48,
                child: Stack(alignment: Alignment.center, children: [
                  if (current && widget.active)
                    AnimatedBuilder(
                        animation: _motion,
                        builder: (_, __) {
                          final wave = Curves.easeInOut.transform(
                              1 - (((_motion.value * 4) % 1) * 2 - 1).abs());
                          return Container(
                              width: 42 + 6 * wave,
                              height: 42 + 6 * wave,
                              decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color:
                                      tint.withValues(alpha: .12 + .1 * wave)));
                        }),
                  AnimatedContainer(
                      duration: duration,
                      curve: Curves.easeOutCubic,
                      width: selected ? 38 : 32,
                      height: selected ? 38 : 32,
                      decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: selected
                              ? tint
                              : done
                                  ? context.cEmerald
                                  : context.cSurface2,
                          border: current && !selected
                              ? Border.all(color: tint, width: 2)
                              : null),
                      child: Icon(
                          done && !selected ? Icons.check_rounded : _icons[i],
                          size: selected ? 21 : 17,
                          color: selected
                              ? (context.isDark
                                  ? CaloraColors.oledBlack
                                  : Colors.white)
                              : done
                                  ? Colors.white
                                  : context.cInk2)),
                ])),
            const SizedBox(height: 2),
            Text(range,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 11.5,
                    color: selected ? tint : context.cInk2,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600)),
            const SizedBox(height: 5),
          ])),
    );
  }
}
