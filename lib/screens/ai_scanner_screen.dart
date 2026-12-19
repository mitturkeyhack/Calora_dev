import 'dart:typed_data';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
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

class _AiScannerScreenState extends State<AiScannerScreen> {
  Uint8List? _photo;

  Future<void> _pick(ImageSource source) async {
    try {
      final image =
          await ImagePicker().pickImage(source: source, maxWidth: 1024);
      if (image == null) return;
      final bytes = await image.readAsBytes();
      if (mounted) setState(() => _photo = bytes);
    } catch (_) {
      if (!mounted) return;
      final tr = CaloraI18n.isTR(widget.state.region);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(tr ? 'Fotoğraf açılamadı.' : 'Could not open photo.'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tr = CaloraI18n.isTR(widget.state.region);
    return SafeArea(
        child: ListView(
      padding: const EdgeInsets.all(18),
      children: [
        Text(tr ? 'Öğün ekle' : 'Add a meal',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: context.cInk)),
        const SizedBox(height: 16),
        ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: AspectRatio(
              aspectRatio: 4 / 3,
              child: _photo == null
                  ? ColoredBox(
                      color: context.cEmeraldSoft,
                      child: Icon(Icons.restaurant_rounded,
                          size: 62, color: context.cEmerald))
                  : Image.memory(_photo!, fit: BoxFit.cover)),
        ),
        const SizedBox(height: 12),
        Wrap(alignment: WrapAlignment.center, spacing: 12, children: [
          OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                  textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
              onPressed: () => _pick(ImageSource.camera),
              icon: const Icon(Icons.camera_alt_outlined),
              label: Text(tr ? 'Kamera' : 'Camera')),
          OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                  textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
              onPressed: () => _pick(ImageSource.gallery),
              icon: const Icon(Icons.photo_outlined),
              label: Text(tr ? 'Galeri' : 'Gallery')),
          if (_photo != null)
            IconButton(
                onPressed: () => setState(() => _photo = null),
                tooltip: tr ? 'Fotoğrafı kaldır' : 'Remove photo',
                icon: const Icon(Icons.close)),
        ]),
        const SizedBox(height: 16),
        Text(tr
            ? 'Fotoğraf yalnızca önizleme içindir. Kalori ve besin değerlerini hesaplamak için yiyeceği ve miktarı seç.'
            : 'The photo is for reference only. Select the food and portion to calculate calories and nutrients.',
            style: TextStyle(fontSize: 12, color: context.cInk2)),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => FoodSearchScreen(state: widget.state))),
          style: FilledButton.styleFrom(
              textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
          icon: const Icon(Icons.search),
          label: Text(tr ? 'Besin ve porsiyon seç' : 'Choose food and portion'),
        ),
      ],
    ));
  }
}
