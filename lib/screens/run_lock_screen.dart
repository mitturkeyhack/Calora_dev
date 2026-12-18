import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../core/i18n.dart';
import '../core/science_engine.dart';
import '../core/theme.dart';
import '../state/calora_state.dart';

class RunLockScreen extends StatefulWidget {
  final CaloraState state;

  const RunLockScreen({super.key, required this.state});

  @override
  State<RunLockScreen> createState() => _RunLockScreenState();
}

class _RunLockScreenState extends State<RunLockScreen> {
  bool _pocketMode = true; // true = OLED Pocket Lock, false = Live Card
  double _sliderVal = 0.0;

  bool _closing = false;

  void _unlock() {
    if (_closing || !mounted || ModalRoute.of(context)?.isCurrent != true) return;
    _closing = true;
    HapticFeedback.heavyImpact();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.state,
      builder: (context, _) {
        final s = widget.state;
        final tr = CaloraI18n.isTR(s.region);
        final distPct = ((s.runDistanceKm / 5.0) * 100).round().clamp(0, 100);
        final now = DateTime.now();
        final clockStr = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light,
          child: PopScope(
            canPop: false, // Prevent accidental back press while locked in pocket!
            child: Scaffold(
              backgroundColor: _pocketMode ? CaloraColors.oledBlack : const Color(0xFF071612),
              body: Container(
                decoration: BoxDecoration(
                  gradient: _pocketMode
                      ? const RadialGradient(
                          center: Alignment(0, -0.6),
                          radius: 1.1,
                          colors: [Color(0x2210B981), CaloraColors.oledBlack],
                        )
                      : const RadialGradient(
                          center: Alignment(0.5, -0.7),
                          radius: 1.25,
                          colors: [Color(0x4010B981), Color(0xFF0A211B), Color(0xFF060C0A)],
                        ),
                ),
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
                    child: LayoutBuilder(builder: (context, bounds) => SingleChildScrollView(
                      child: ConstrainedBox(constraints: BoxConstraints(minHeight: bounds.maxHeight),
                      child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // Top Mode Switcher Pill
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.07),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
                          ),
                          child: Row(
                            children: [
                              _ModeTab(
                                label: tr ? 'Cep Kilidi (OLED)' : 'Pocket Lock (OLED)',
                                active: _pocketMode,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setState(() => _pocketMode = true);
                                },
                              ),
                              _ModeTab(
                                label: tr ? 'Canlı Kart' : 'Live Card',
                                active: !_pocketMode,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setState(() => _pocketMode = false);
                                },
                              ),
                            ],
                          ),
                        ),

                        if (_pocketMode) ...[
                          // OLED POCKET LOCK CONTENT
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            runSpacing: 6,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 9,
                                    height: 9,
                                    decoration: BoxDecoration(
                                      color: s.runActive ? CaloraColors.emeraldGlow : CaloraColors.amberLight,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    s.runActive
                                        ? (tr ? 'EKRAN KİLİTLİ' : 'SCREEN LOCKED')
                                        : (tr ? 'DURAKLATILDI' : 'PAUSED'),
                                    style: const TextStyle(
                                      color: CaloraColors.emeraldGlow,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 1.0,
                                    ),
                                  ),
                                ],
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  s.gpsSignalLive ? 'GPS ±${s.gpsAccuracyM}m • ${s.runCurrentMet.toStringAsFixed(1)} MET' : 'GPS —',
                                  style: const TextStyle(color: Color(0xFFD1FAE5), fontSize: 12, fontWeight: FontWeight.w700),
                                ),
                              ),
                            ],
                          ),

                          // Hero Glare-Proof OLED Stopwatch
                          Column(
                            children: [
                              Text(
                                '${s.activityName} • ${tr ? 'Süre' : 'Elapsed'}',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.55),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.4,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                ScienceEngine.formatDuration(s.runSeconds),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 52,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: -1.5,
                                  height: 1.0,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  SizedBox(
                                    width: 150,
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(99),
                                      child: LinearProgressIndicator(
                                        value: distPct / 100.0,
                                        minHeight: 6,
                                        backgroundColor: Colors.white.withValues(alpha: 0.14),
                                        valueColor: const AlwaysStoppedAnimation(CaloraColors.emeraldGlow),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '$distPct% • 5 km',
                                    style: const TextStyle(color: CaloraColors.emeraldGlow, fontSize: 12, fontWeight: FontWeight.w800),
                                  ),
                                ],
                              ),
                            ],
                          ),

                          // 2x2 High-Contrast OLED Telemetry Cards
                          Column(
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: _OledTile(
                                      label: tr ? 'Mesafe' : 'Distance',
                                      value: ScienceEngine.formatDist(s.runDistanceKm, imperial: s.imperialUnits),
                                      color: CaloraColors.emeraldGlow,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: _OledTile(
                                      label: tr ? 'Anlık Tempo' : 'Current Pace',
                                      value: ScienceEngine.formatPace(s.runInstPaceSec, imperial: s.imperialUnits),
                                      color: CaloraColors.waterLight,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: _OledTile(
                                      label: tr ? 'Aktif Kalori' : 'Active Burn',
                                      value: '≈${s.runActiveKcal.round()} kcal',
                                      color: CaloraColors.coralLight,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: _OledTile(
                                      label: s.runActivity == CardioActivity.cycle ? (tr ? 'Tırmanış' : 'Ascent') : (tr ? 'Tırmanış / ≈ Adım' : 'Ascent / ≈ Steps'),
                                      value: s.runActivity == CardioActivity.cycle ? '+${s.runElevationM.round()} m' : '+${s.runElevationM.round()}m • ${s.runSteps}',
                                      color: Colors.white,
                                      compact: true,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),

                          // Effort Zone Bar
                          Container(
                            padding: const EdgeInsets.all(13),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.05),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.09)),
                            ),
                            child: Column(
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '● ${tr ? s.runZoneLabelTR : s.runZoneLabelEN}',
                                        style: const TextStyle(color: Color(0xFF6EE7B7), fontSize: 12, fontWeight: FontWeight.w800),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    Text(
                                      '${tr ? 'Ort.' : 'Avg'} ${ScienceEngine.formatPace(s.runAvgPaceSec, imperial: s.imperialUnits)}',
                                      style: TextStyle(color: Colors.white.withValues(alpha: 0.78), fontSize: 12, fontWeight: FontWeight.w700),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: List.generate(5, (idx) {
                                    final zoneNum = idx + 1;
                                    final colors = [
                                      Colors.blueGrey,
                                      CaloraColors.waterLight,
                                      CaloraColors.emeraldGlow,
                                      CaloraColors.amberLight,
                                      CaloraColors.coralLight,
                                    ];
                                    final active = zoneNum == s.runZoneIndex;
                                    return Expanded(
                                      child: Container(
                                        height: 7,
                                        margin: EdgeInsets.only(right: idx == 4 ? 0 : 6),
                                        decoration: BoxDecoration(
                                          color: colors[idx].withValues(alpha: active ? 1.0 : 0.28),
                                          borderRadius: BorderRadius.circular(99),
                                        ),
                                      ),
                                    );
                                  }),
                                ),
                              ],
                            ),
                          ),

                          // Real Tactile Slide-to-Unlock Bar
                          Column(
                            children: [
                              Container(
                                height: 58,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
                                ),
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: FractionallySizedBox(
                                        widthFactor: (_sliderVal + 0.14).clamp(0.0, 1.0),
                                        child: Container(
                                          decoration: BoxDecoration(
                                            color: CaloraColors.emerald.withValues(alpha: 0.32),
                                            borderRadius: BorderRadius.circular(999),
                                          ),
                                        ),
                                      ),
                                    ),
                                    Opacity(
                                      opacity: (1.0 - _sliderVal * 1.6).clamp(0.0, 1.0),
                                      child: Padding(
                                        padding: const EdgeInsets.only(left: 28),
                                        child: Text(
                                          tr ? 'Kilidi açmak için kaydır →' : 'Slide to unlock →',
                                          style: TextStyle(
                                            color: Colors.white.withValues(alpha: 0.85),
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ),
                                    SliderTheme(
                                      data: SliderTheme.of(context).copyWith(
                                        trackHeight: 54,
                                        activeTrackColor: Colors.transparent,
                                        inactiveTrackColor: Colors.transparent,
                                        thumbColor: CaloraColors.emerald,
                                        overlayColor: CaloraColors.emerald.withValues(alpha: 0.2),
                                        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 23),
                                      ),
                                      child: Slider(
                                        value: _sliderVal,
                                        onChanged: (v) {
                                          setState(() => _sliderVal = v);
                                        },
                                        onChangeEnd: (v) {
                                          if (v >= 0.86) {
                                            _unlock();
                                          } else {
                                            setState(() => _sliderVal = 0.0);
                                          }
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                tr ? 'Cepte yanlış dokunuş koruması' : 'Pocket touch protection',
                                style: TextStyle(color: Colors.white.withValues(alpha: 0.45), fontSize: 11.5),
                              ),
                            ],
                          ),
                        ] else ...[
                          // In-app live workout card
                          Column(
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.lock_outline_rounded, size: 15, color: Colors.white.withValues(alpha: 0.78)),
                                  const SizedBox(width: 6),
                                  Text(
                                    CaloraI18n.formattedToday(s.region),
                                    style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 13, fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                clockStr,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 64,
                                  fontWeight: FontWeight.w900,
                                  height: 1.0,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                          ),

                          // Glassmorphic Calora Live Widget Card
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: const Color(0xCC0D1915),
                              borderRadius: BorderRadius.circular(26),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
                            ),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(10),
                                      child: Image.asset('assets/images/calora_icon.png', width: 36, height: 36, fit: BoxFit.cover),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Calora • ${s.activityName}',
                                            style: const TextStyle(color: CaloraColors.emeraldGlow, fontSize: 12, fontWeight: FontWeight.w900),
                                          ),
                                          Text(
                                            s.gpsSignalLive ? 'GPS ±${s.gpsAccuracyM}m • ${s.runCurrentMet.toStringAsFixed(1)} MET' : 'GPS —',
                                            style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 11.5),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      ScienceEngine.formatDuration(s.runSeconds),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 17,
                                        fontWeight: FontWeight.w900,
                                        fontFeatures: [FontFeature.tabularFigures()],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                Row(
                                  children: [
                                    _WidgetCol(label: tr ? 'Mesafe' : 'Dist', val: ScienceEngine.formatDist(s.runDistanceKm, imperial: s.imperialUnits), color: CaloraColors.emeraldGlow),
                                    const SizedBox(width: 8),
                                    _WidgetCol(label: tr ? 'Tempo' : 'Pace', val: ScienceEngine.formatPace(s.runInstPaceSec, imperial: s.imperialUnits), color: CaloraColors.waterLight),
                                    const SizedBox(width: 8),
                                    _WidgetCol(label: 'kcal', val: '≈${s.runActiveKcal.round()}', color: CaloraColors.coralLight),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(99),
                                  child: LinearProgressIndicator(
                                    value: distPct / 100.0,
                                    minHeight: 7,
                                    backgroundColor: Colors.white.withValues(alpha: 0.14),
                                    valueColor: const AlwaysStoppedAnimation(CaloraColors.emeraldGlow),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Row(
                                  children: [
                                    Expanded(
                                      child: ElevatedButton(
                                        onPressed: s.toggleRun,
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: s.runActive ? CaloraColors.amber : CaloraColors.emerald,
                                          foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(vertical: 11),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                                        ),
                                        child: Text(
                                          s.runActive ? (tr ? '⏸ Duraklat' : '⏸ Pause') : (tr ? '▶ Devam Et' : '▶ Resume'),
                                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: OutlinedButton(
                                        onPressed: _unlock,
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: Colors.white,
                                          side: BorderSide(color: Colors.white.withValues(alpha: 0.22)),
                                          padding: const EdgeInsets.symmetric(vertical: 11),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                                        ),
                                        child: Text(tr ? 'Geri dön' : 'Return', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),

                          Text(
                            tr ? 'Android kilit ekranında görmek için bildirimlere ve konuma izin ver.'
                               : 'Allow location and notifications to show your workout on the Android lock screen.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 13),
                          ),
                        ],
                      ],
                    )))),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ModeTab extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _ModeTab({required this.label, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: active ? CaloraColors.emerald : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              color: active ? Colors.white : Colors.white.withValues(alpha: 0.62),
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}

class _OledTile extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final bool compact;

  const _OledTile({required this.label, required this.value, required this.color, this.compact = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: Colors.white.withValues(alpha: 0.60), fontSize: 12, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: compact ? 16 : 21,
              fontWeight: FontWeight.w900,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _WidgetCol extends StatelessWidget {
  final String label;
  final String val;
  final Color color;

  const _WidgetCol({required this.label, required this.val, required this.color});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(14)),
        child: Column(
          children: [
            FittedBox(fit: BoxFit.scaleDown, child: Text(val, style: TextStyle(color: color, fontSize: 14, fontWeight: FontWeight.w900))),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 11.5)),
          ],
        ),
      ),
    );
  }
}
