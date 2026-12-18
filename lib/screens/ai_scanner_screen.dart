import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import '../core/i18n.dart';
import '../core/theme.dart';
import '../state/calora_state.dart';
import 'food_search_screen.dart';

class AiScannerScreen extends StatefulWidget {
  final CaloraState state;

  const AiScannerScreen({super.key, required this.state});

  @override
  State<AiScannerScreen> createState() => _AiScannerScreenState();
}

class _AiScannerScreenState extends State<AiScannerScreen> with SingleTickerProviderStateMixin {
  late AnimationController _scanCtrl;
  File? _capturedImage;

  @override
  void initState() {
    super.initState();
    _scanCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..repeat(reverse: true);
  }

  @override
  void dispose() {
    _scanCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final xfile = await picker.pickImage(source: source, maxWidth: 1024, imageQuality: 85);
      if (xfile != null && mounted) {
        setState(() => _capturedImage = File(xfile.path));
      }
    } catch (_) {
      if (!mounted) return;
      final tr = CaloraI18n.isTR(widget.state.region);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(tr ? 'Fotoğraf açılamadı.' : 'Could not open photo.'),
      ));
    }
  }

  void _search() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => FoodSearchScreen(state: widget.state)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final tr = CaloraI18n.isTR(s.region);

    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header + Vector Search Button
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tr ? 'Yemek Fotoğrafı' : 'Meal Photo', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: context.cInk)),
                      Text(
                        tr ? 'Otomatik analiz yok. Besini ve porsiyonu kendin seç.' : 'No automatic analysis. Select the food and portion manually.',
                        style: TextStyle(fontSize: 12, color: context.cInk2),
                      ),
                    ],
                  ),
                ),
                InkWell(
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => FoodSearchScreen(state: s)),
                  ),
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: context.cSurface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: context.cBorder),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.search_rounded, size: 17, color: context.cEmerald),
                        const SizedBox(width: 5),
                        Text(tr ? 'Besin Ara' : 'Search', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: context.cInk)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Viewfinder + Animated Laser Beam + Food Pins
            ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: SizedBox(
                height: 230,
                width: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _capturedImage != null
                        ? Image.file(_capturedImage!, fit: BoxFit.cover)
                        : Image.asset('assets/images/sample_meal.jpg', fit: BoxFit.cover),
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.black.withValues(alpha: 0.25), Colors.transparent, Colors.black.withValues(alpha: 0.45)],
                        ),
                      ),
                    ),
                    if (_capturedImage == null) ...[
                      AnimatedBuilder(
                        animation: _scanCtrl,
                        builder: (_, __) => Positioned(
                          top: 16 + _scanCtrl.value * 195,
                          left: 14,
                          right: 14,
                          child: Container(
                            height: 2.5,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(colors: [Colors.transparent, CaloraColors.emeraldGlow, Colors.transparent]),
                              boxShadow: [BoxShadow(color: CaloraColors.emeraldGlow.withValues(alpha: 0.8), blurRadius: 10)],
                            ),
                          ),
                        ),
                      ),
                      Positioned(top: 16, left: 14, child: _FoodPin(text: tr ? '🍅 Domates • 40' : '🍅 Tomato • 40')),
                      Positioned(top: 44, right: 14, child: _FoodPin(text: tr ? '🥑 Avokado • 140' : '🥑 Avocado • 140', emerald: true)),
                      Positioned(bottom: 46, left: 14, child: _FoodPin(text: tr ? '🐟 Somon • 280' : '🐟 Salmon • 280', emerald: true)),
                      Positioned(bottom: 14, right: 14, child: _FoodPin(text: tr ? '🌾 Kinoa • 125' : '🌾 Quinoa • 125')),
                    ] else Positioned(
                      top: 8, right: 8,
                      child: IconButton.filled(
                        tooltip: tr ? 'Fotoğrafı kaldır' : 'Remove photo',
                        onPressed: () => setState(() => _capturedImage = null),
                        icon: const Icon(Icons.close),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),

            // Real Android Camera / Gallery Capture Row
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickPhoto(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt_rounded, size: 18),
                    label: Text(tr ? 'Kamera ile Çek' : 'Take Photo', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: context.cInk,
                      side: BorderSide(color: context.cBorder),
                      backgroundColor: context.cSurface,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickPhoto(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_rounded, size: 18),
                    label: Text(tr ? 'Galeriden Seç' : 'From Gallery', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: context.cInk,
                      side: BorderSide(color: context.cBorder),
                      backgroundColor: context.cSurface,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            if (_capturedImage == null)
            Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: context.cSurface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: context.cBorder),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tr ? 'Akdeniz Somon & Kinoa Kasesi' : 'Mediterranean Salmon Bowl',
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: context.cInk),
                            ),
                            Text(tr ? 'Örnek öğün • 1 porsiyon' : 'Sample meal • 1 serving', style: TextStyle(fontSize: 12, color: context.cInk2)),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text('585', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: context.cEmerald)),
                          Text('kcal', style: TextStyle(fontSize: 11.5, color: context.cInk3)),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _MacroBox(val: '42g', label: 'Protein', color: CaloraColors.emerald),
                      const SizedBox(width: 8),
                      _MacroBox(val: '36g', label: tr ? 'Karb' : 'Carbs', color: CaloraColors.amber),
                      const SizedBox(width: 8),
                      _MacroBox(val: '28g', label: tr ? 'Yağ' : 'Fat', color: CaloraColors.coral),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _search,
                icon: const Icon(Icons.search),
                label: Text(tr ? 'Besin seç ve günlüğe ekle' : 'Choose food to log'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FoodPin extends StatelessWidget {
  final String text;
  final bool emerald;

  const _FoodPin({required this.text, this.emerald = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: emerald ? const Color(0xE60E9F6E) : const Color(0xCC0F1714),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800)),
    );
  }
}

class _MacroBox extends StatelessWidget {
  final String val;
  final String label;
  final Color color;

  const _MacroBox({required this.val, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(color: context.cSurface2, borderRadius: BorderRadius.circular(12)),
        child: Column(
          children: [
            Text(val, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: color)),
            Text(label, style: TextStyle(fontSize: 11.5, color: context.cInk2)),
          ],
        ),
      ),
    );
  }
}
