import 'package:material_ui/material_ui.dart';
import '../core/i18n.dart';
import '../core/science_engine.dart';
import '../core/theme.dart';
import '../state/calora_state.dart';
import '../widgets/calora_painters.dart';
import '../widgets/fasting_phases.dart';

class FastingScreen extends StatelessWidget {
  final CaloraState state;

  const FastingScreen({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    final tr = CaloraI18n.isTR(state.region);
    final planHours = int.tryParse(state.fastingPlan.split(':').first) ?? 16;
    final seconds = state.fastingSeconds;
    final target = planHours * 3600;
    final progress = (seconds / target).clamp(0.0, 1.0);
    final paused = !state.fastingActive && seconds > 0;

    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                    child: Text(tr ? 'Aralıklı Oruç' : 'Intermittent Fasting',
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: context.cInk))),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                      color: context.cAmberSoft,
                      borderRadius: BorderRadius.circular(999)),
                  child: Text(
                      state.fastingActive
                          ? (tr ? 'Aktif' : 'Active')
                          : paused
                              ? (tr ? 'Duraklatıldı' : 'Paused')
                              : (tr ? 'Hazır' : 'Ready'),
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: context.cAmber)),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Protocol Selector + Clear Scientific Guide Box
            Row(
              children: ['14:10', '16:8', '18:6', '20:4'].map((p) {
                final active = state.fastingPlan == p;
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: GestureDetector(
                      onTap: () => state.setFastingPlan(p),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: active ? CaloraColors.amber : context.cSurface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                              color: active
                                  ? CaloraColors.amber
                                  : context.cBorder),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          p,
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: active ? Colors.white : context.cInk),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: context.cSurface,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: context.cBorder),
              ),
              child: LayoutBuilder(builder: (context, bounds) {
                final compact = bounds.maxWidth < 270 ||
                    MediaQuery.textScalerOf(context).scale(14) > 18;
                final ring = SizedBox.square(
                  dimension: 144,
                  child: CustomPaint(
                    painter: RingGaugePainter(
                      progress: progress,
                      trackColor: context.cSurface2,
                      progressColor: CaloraColors.amber,
                      strokeWidth: 9,
                    ),
                    child: Center(
                        child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                          Text(tr ? 'GEÇEN SÜRE' : 'ELAPSED',
                              style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: context.cInk2)),
                          const SizedBox(height: 4),
                          Text(ScienceEngine.formatDuration(seconds),
                              style: TextStyle(
                                  fontSize: 25,
                                  fontWeight: FontWeight.w900,
                                  color: context.cInk,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures()
                                  ])),
                          const SizedBox(height: 3),
                          Text('${(progress * 100).floor()}%',
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: context.cAmber)),
                        ]),
                      ),
                    )),
                  ),
                );
                final controls = Column(
                  crossAxisAlignment: compact
                      ? CrossAxisAlignment.center
                      : CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                        CaloraI18n.fastingGuide(
                            state.fastingPlan, state.region),
                        style: TextStyle(
                            color: context.cInk2,
                            fontWeight: FontWeight.w600,
                            fontSize: 12)),
                    const SizedBox(height: 6),
                    Text(
                        seconds >= target
                            ? (tr ? 'Hedefe ulaştın' : 'Goal reached')
                            : '${tr ? "Kalan" : "Left"} ${ScienceEngine.formatDuration(target - seconds)}',
                        style: TextStyle(
                            color: context.cInk,
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            fontFeatures: const [
                              FontFeature.tabularFigures()
                            ])),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                          onPressed: state.toggleFasting,
                          icon: Icon(
                              state.fastingActive
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              size: 20),
                          style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 46),
                              backgroundColor: state.fastingActive
                                  ? const Color(0xffb45309)
                                  : CaloraColors.emeraldDark,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 10),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(15))),
                          label: Text(
                              state.fastingActive
                                  ? (tr ? 'Duraklat' : 'Pause')
                                  : paused
                                      ? (tr ? 'Devam et' : 'Resume')
                                      : (tr ? 'Orucu başlat' : 'Start fast'),
                              style: const TextStyle(
                                  fontSize: 14, fontWeight: FontWeight.w800))),
                    ),
                    if (paused || state.fastingActive)
                      TextButton(
                        onPressed: () async {
                          final reset = await showDialog<bool>(
                            context: context,
                            builder: (dialog) => AlertDialog(
                              title: Text(tr ? 'Oruç sayacını sıfırla?' : 'Reset fasting timer?'),
                              content: Text(tr
                                  ? 'Sayaç sıfırlanır ve bu orucun kalan bildirimleri iptal edilir.'
                                  : 'The timer will reset and remaining alerts for this fast will be cancelled.'),
                              actions: [
                                TextButton(
                                    onPressed: () =>
                                        Navigator.pop(dialog, false),
                                    child: Text(tr ? 'Vazgeç' : 'Cancel')),
                                TextButton(
                                    onPressed: () =>
                                        Navigator.pop(dialog, true),
                                    child: Text(tr ? 'Bitir' : 'End')),
                              ],
                            ),
                          );
                          if (reset == true && context.mounted) {
                            state.resetFast();
                          }
                        },
                        child: Text(tr ? 'Bitir ve sıfırla' : 'End & reset',
                            style: const TextStyle(fontSize: 12.5)),
                      ),
                  ],
                );
                return compact
                    ? Column(
                        children: [ring, const SizedBox(height: 12), controls])
                    : Row(children: [
                        ring,
                        const SizedBox(width: 16),
                        Expanded(child: controls)
                      ]);
              }),
            ),
            const SizedBox(height: 14),
            FastingPhases(
              seconds: seconds,
              active: state.fastingActive,
              visible: state.currentTabIndex == 3,
              tr: tr,
            ),
            const SizedBox(height: 10),
            Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                    tr
                        ? 'Fazlar geçen süreye göre tahmin edilir. Metabolik ölçüm yapılmaz.'
                        : 'Phases are estimated from elapsed time. No metabolic measurements are taken.',
                    style: TextStyle(
                        fontSize: 12, height: 1.35, color: context.cInk2))),
          ],
        ),
      ),
    );
  }
}
