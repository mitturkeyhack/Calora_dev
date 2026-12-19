import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../core/i18n.dart';
import '../core/theme.dart';
import '../data/food_models.dart';
import '../services/account_service.dart';
import '../services/meal_analysis.dart';
import '../state/calora_state.dart';
import '../widgets/calora_painters.dart';
import 'food_search_screen.dart';

class AiScannerScreen extends StatefulWidget {
  final CaloraState state;
  const AiScannerScreen({super.key, required this.state});

  @override
  State<AiScannerScreen> createState() => _AiScannerScreenState();
}

class _AiScannerScreenState extends State<AiScannerScreen>
    with SingleTickerProviderStateMixin {
  Uint8List? _photo;
  bool _busy = false;
  String? _notice;
  final _portions = <FoodItem, double>{};
  MealSlot _slot = MealSlot.lunch;
  late final _scan = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 2300));
  bool get tr => CaloraI18n.isTR(widget.state.region);

  @override
  void dispose() {
    _scan.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    try {
      final image = await ImagePicker().pickImage(
          source: source,
          maxWidth: 1024,
          maxHeight: 1024,
          imageQuality: 87,
          requestFullMetadata: false);
      if (image == null || !mounted) return;
      // Re-encode only the selected pixels. Do not forward EXIF or coordinates.
      final codec = await ui.instantiateImageCodec(await image.readAsBytes(),
          targetWidth: 850, allowUpscaling: false);
      try {
        final frame = await codec.getNextFrame();
        try {
          final png =
              await frame.image.toByteData(format: ui.ImageByteFormat.png);
          if (png == null || png.lengthInBytes > 3 * 1024 * 1024) {
            throw const FormatException();
          }
          if (mounted) {
            setState(() {
              _photo =
                  png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
              _portions.clear();
              _notice = null;
            });
          }
        } finally {
          frame.image.dispose();
        }
      } finally {
        codec.dispose();
      }
    } on Exception {
      if (mounted) {
        setState(() => _notice = tr
            ? 'Fotoğraf açılamadı. Daha küçük bir fotoğraf seç.'
            : 'Unable to open photo. Choose a smaller image.');
      }
    }
  }

  Future<void> _analyze() async {
    final image = _photo;
    if (_busy || image == null) return;
    if (!Accounts.ready ||
        Accounts.user == null ||
        !Accounts.user!.emailVerified) {
      setState(() => _notice = !Accounts.ready
          ? (tr
              ? 'Bu sürümde Firebase ve Gemini kurulumu eksik. Besinleri elle ekleyebilirsin.'
              : 'Firebase and Gemini setup is missing. You can add foods manually.')
          : (tr
              ? 'Profilinden giriş yap ve e-posta adresini doğrula.'
              : 'Sign in and verify your email in Profile.'));
      return;
    }
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      final foods = await MealAnalysis.analyze(image, tr: tr);
      if (!mounted) return;
      _portions.clear();
      for (final f in foods) {
        _portions[f] = f.servingGrams;
      }
      if (foods.isEmpty) {
        _notice =
            tr ? 'Belirgin bir yiyecek bulunamadı.' : 'No clear food detected.';
      }
    } on AnalysisFailure catch (e) {
      _notice = switch (e.status) {
        401 || 403 => tr
            ? 'Oturumunu ve e-posta doğrulamanı kontrol et.'
            : 'Check your sign-in and email verification.',
        429 => tr
            ? 'Analiz sınırına ulaşıldı. Daha sonra tekrar dene.'
            : 'Analysis limit reached. Try later.',
        422 => tr
            ? 'Fotoğraf yorumlanamadı. Daha net bir fotoğraf seç.'
            : 'Choose a clearer photo.',
        _ => tr
            ? 'Analiz servisine ulaşılamadı.'
            : 'Analysis service unavailable.',
      };
    } on Exception {
      _notice = tr
          ? 'Analiz tamamlanamadı. Tekrar dene.'
          : 'Analysis failed. Please retry.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _save() {
    if (_portions.isEmpty || _busy) return;
    final meal = MealAnalysis.total(_portions);
    final state = widget.state;
    final entry = state.addFoodMeal(
        food: meal,
        slot: _slot,
        byGram: true,
        qty: 1,
        customGrams: meal.servingGrams);
    setState(() {
      _portions.clear();
      _photo = null;
      _notice = null;
    });
    showCaloraUndoPill(context,
        message: tr
            ? 'Tahmini öğün eklendi (+${entry.kcal} kcal)'
            : 'Meal estimate added (+${entry.kcal} kcal)',
        undoLabel: tr ? 'Geri al' : 'Undo',
        onUndo: () => state.removeMeal(entry.id));
  }

  Widget _pin(String text) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
          color: const Color(0xd0182421),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white30)),
      child: Text(text,
          style: const TextStyle(
              color: Colors.white,
              fontSize: 11.5,
              fontWeight: FontWeight.w700)));

  Widget _viewfinder() {
    final sample = _photo == null;
    final animate = widget.state.currentTabIndex == 2 &&
        !MediaQuery.disableAnimationsOf(context) &&
        (sample || _busy);
    if (animate && !_scan.isAnimating) _scan.repeat(reverse: true);
    if (!animate && _scan.isAnimating) _scan.stop();
    return ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: SizedBox(
            height: 236,
            child: Stack(fit: StackFit.expand, children: [
              sample
                  ? Image.asset('assets/images/sample_meal.jpg',
                      fit: BoxFit.cover)
                  : Image.memory(_photo!, fit: BoxFit.cover),
              const DecoratedBox(
                  decoration: BoxDecoration(
                      gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                    Color(0x66000000),
                    Colors.transparent,
                    Color(0x66000000)
                  ]))),
              if (animate)
                AnimatedBuilder(
                    animation: _scan,
                    builder: (_, __) => Positioned(
                        top: 14 + _scan.value * 208,
                        left: 14,
                        right: 14,
                        child: Container(
                            height: 2.5,
                            decoration: BoxDecoration(
                                gradient: const LinearGradient(colors: [
                                  Colors.transparent,
                                  CaloraColors.emeraldGlow,
                                  Colors.transparent
                                ]),
                                boxShadow: [
                                  BoxShadow(
                                      color: CaloraColors.emeraldGlow
                                          .withValues(alpha: 0.8),
                                      blurRadius: 10)
                                ])))),
              if (sample) ...[
                Positioned(
                    top: 14,
                    left: 14,
                    child: _pin(tr ? 'Örnek fotoğraf' : 'Sample photo')),
                Positioned(
                    top: 60,
                    right: 12,
                    child: _pin(tr ? '🥑 Avokado' : '🥑 Avocado')),
                Positioned(
                    bottom: 44, left: 12, child: _pin(tr ? 'Somon' : 'Salmon')),
                Positioned(
                    bottom: 14,
                    right: 14,
                    child: _pin(tr ? 'Kinoa' : 'Quinoa')),
              ] else
                Positioned(
                    top: 10,
                    right: 10,
                    child: IconButton.filled(
                        tooltip: tr ? 'Fotoğrafı kaldır' : 'Remove photo',
                        style: IconButton.styleFrom(
                            backgroundColor: Colors.black54),
                        onPressed: _busy
                            ? null
                            : () => setState(() {
                                  _photo = null;
                                  _portions.clear();
                                  _notice = null;
                                }),
                        icon: const Icon(Icons.close_rounded,
                            color: Colors.white))),
            ])));
  }

  Widget _review() {
    final meal = MealAnalysis.total(_portions);
    final region = widget.state.region;
    return Container(
        decoration: BoxDecoration(
            color: context.cSurface,
            border: Border.all(color: context.cBorder),
            borderRadius: BorderRadius.circular(22)),
        padding: const EdgeInsets.all(14),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(
              tr
                  ? 'AI tahmini • Porsiyonları kontrol et'
                  : 'AI estimate • Review portions',
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: context.cInk)),
          for (final entry in _portions.entries) ...[
            const Divider(),
            Text(entry.key.nameTR,
                style: TextStyle(
                    color: context.cInk,
                    fontSize: 13,
                    fontWeight: FontWeight.w700)),
            Row(children: [
              IconButton(
                  onPressed: entry.value <= 10
                      ? null
                      : () => setState(
                          () => _portions[entry.key] = entry.value - 10),
                  icon: const Icon(Icons.remove_circle_outline)),
              Expanded(
                  child: Text(
                      '${entry.value.round()} g • ${(entry.key.kcal * entry.value / entry.key.servingGrams).round()} kcal',
                      textAlign: TextAlign.center)),
              IconButton(
                  onPressed: entry.value >= 5000
                      ? null
                      : () => setState(
                          () => _portions[entry.key] = entry.value + 10),
                  icon: const Icon(Icons.add_circle_outline)),
              IconButton(
                  tooltip: tr ? 'Çıkar' : 'Remove',
                  onPressed: () => setState(() => _portions.remove(entry.key)),
                  icon: const Icon(Icons.delete_outline_rounded)),
            ])
          ],
          Text(
              'P ${meal.protein.round()} g   •   ${tr ? "K" : "C"} ${meal.carbs.round()} g   •   ${tr ? "Y" : "F"} ${meal.fat.round()} g',
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: context.cEmerald)),
          const SizedBox(height: 8),
          Wrap(spacing: 6, children: [
            for (final s in MealSlot.values)
              ChoiceChip(
                  showCheckmark: false,
                  label: Text(mealSlotLabel(s, region),
                      style: const TextStyle(fontSize: 12)),
                  selected: s == _slot,
                  onSelected: (_) => setState(() => _slot = s))
          ]),
          const SizedBox(height: 8),
          FilledButton(
              onPressed: _save,
              child: Text(
                  '${tr ? "Günlüğe ekle" : "Add to diary"} • ${meal.kcal.round()} kcal')),
        ]));
  }

  @override
  Widget build(BuildContext context) {
    final note = TextStyle(fontSize: 12, color: context.cInk2, height: 1.45);
    return SafeArea(
        child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 22),
            children: [
          Text(tr ? 'AI Yemek Tarayıcı' : 'AI Meal Scanner',
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: context.cInk)),
          const SizedBox(height: 4),
          Text(
              tr
                  ? 'Fotoğrafını seç, tahmini porsiyonları incele.'
                  : 'Choose a photo and review the estimated portions.',
              style: note),
          const SizedBox(height: 12),
          _viewfinder(),
          const SizedBox(height: 12),
          Row(children: [
            for (final source in [ImageSource.camera, ImageSource.gallery]) ...[
              if (source == ImageSource.gallery) const SizedBox(width: 8),
              Expanded(
                  child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          minimumSize: const Size(0, 46)),
                      onPressed: _busy ? null : () => _pick(source),
                      icon: Icon(
                          source == ImageSource.camera
                              ? Icons.camera_alt_outlined
                              : Icons.photo_outlined,
                          size: 18),
                      label: Text(
                          source == ImageSource.camera
                              ? (tr ? 'Kamera' : 'Camera')
                              : (tr ? 'Galeri' : 'Gallery'),
                          style: const TextStyle(
                              fontSize: 12.5, fontWeight: FontWeight.w800))))
            ]
          ]),
          if (_photo != null && _portions.isEmpty) ...[
            const SizedBox(height: 10),
            Text(
                tr
                    ? 'Analiz için seçtiğin fotoğraf Gemini’ye gönderilir. Kalori ve besin değerleri tahminidir.'
                    : 'Analysis sends your selected photo to Gemini. Nutrition values are estimates.',
                style: note),
            const SizedBox(height: 8),
            FilledButton.icon(
                onPressed: _busy ? null : _analyze,
                icon: _busy
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.auto_awesome_rounded, size: 18),
                label: Text(_busy
                    ? (tr ? 'Analiz ediliyor…' : 'Analyzing…')
                    : (tr ? 'Gemini ile analiz et' : 'Analyze with Gemini'))),
          ],
          if (_notice != null)
            Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(_notice!, style: note)),
          if (_portions.isNotEmpty) _review(),
          const SizedBox(height: 14),
          FilledButton.icon(
              style: FilledButton.styleFrom(
                  backgroundColor: context.cEmeraldSoft,
                  foregroundColor: context.cEmerald,
                  minimumSize: const Size(0, 46)),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => FoodSearchScreen(state: widget.state))),
              icon: const Icon(Icons.search),
              label: Text(
                  tr ? 'Besin ve porsiyon seç' : 'Choose food and portion',
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w800))),
        ]));
  }
}
