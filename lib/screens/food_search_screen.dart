import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../core/i18n.dart';
import '../core/theme.dart';
import '../data/food_catalog.dart';
import '../data/food_models.dart';
import '../data/open_food_facts_service.dart';
import '../state/calora_state.dart';
import '../widgets/calora_painters.dart';

class FoodSearchScreen extends StatefulWidget {
  final CaloraState state;

  const FoodSearchScreen({super.key, required this.state});

  @override
  State<FoodSearchScreen> createState() => _FoodSearchScreenState();
}

class _FoodSearchScreenState extends State<FoodSearchScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  FoodCategory _category = FoodCategory.all;
  MealSlot _slot = MealSlot.breakfast;
  static final _initialFood = kFoodCatalog.firstWhere((item) => item.id == 'tam_bugday');
  String? _expandedId = _initialFood.id;
  bool _byGram = false;
  double _qty = 1.0;
  double _customGrams = _initialFood.servingGrams;

  int _searchId = 0;
  DateTime? _cachedAt;
  bool _searchingOnline = false;
  List<FoodItem> _onlineResults = [];
  String _lastOnlineQuery = '';

  @override
  void dispose() {
    _results.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  final _results = ScrollController();

  void _restartList() {
    if (_results.hasClients) _results.jumpTo(0);
  }

  Future<void> _runOnlineSearch() async {
    final q = _searchCtrl.text.trim();
    if (_category != FoodCategory.all || q.length < 2 || (_searchingOnline && _lastOnlineQuery == q)) return;
    FocusScope.of(context).unfocus();
    final request = ++_searchId;
    setState(() {
      _searchingOnline = true;
      _cachedAt = null;
      _lastOnlineQuery = q;
      _onlineResults = [];
    });
    final tr = CaloraI18n.isTR(widget.state.region);
    try {
      final res = await OpenFoodFactsService.lookup(q, widget.state.region, accountId:widget.state.accountId);
      if (!mounted || request != _searchId) return;
      _restartList();
      setState(() {
        _onlineResults = res.items;
        _cachedAt = res.saved;
      });
      if (res.items.isEmpty && _searchCtrl.text.trim() == q) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(tr ? 'Kalori bilgisi olan ürün bulunamadı.' : 'No products with calorie data found.'),
        ));
      }
    } on Exception {
      if (!mounted || request != _searchId || _searchCtrl.text.trim() != q) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(tr ? 'Open Food Facts’e ulaşılamadı. Tekrar deneyebilirsin.' : 'Could not reach Open Food Facts. Please try again.'),
      ));
    } finally {
      if (mounted && request == _searchId) setState(() => _searchingOnline = false);
    }
  }

  Future<void> _editAmount(FoodItem food) async {
    final tr = CaloraI18n.isTR(widget.state.region);
    final unit = food.measure;
    final form = GlobalKey<FormState>();
    final amount = await showDialog<double>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(tr ? 'Miktar ($unit)' : 'Amount ($unit)'),
        content: Form(
          key: form,
          child: TextFormField(
            autofocus: true,
            initialValue: _amountText(_customGrams),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(suffixText: unit),
            validator: (text) {
              final value = double.tryParse((text ?? '').replaceAll(',', '.'));
              if (value == null || !value.isFinite || value < 0.1 || value > 10000) {
                return tr ? '0,1 ile 10.000 arasında gir.' : 'Enter 0.1 to 10,000.';
              }
              return null;
            },
            onSaved: (text) => Navigator.of(dialog).pop(double.parse(text!.replaceAll(',', '.'))),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialog).pop(), child: Text(tr ? 'İptal' : 'Cancel')),
          FilledButton(onPressed: () {
            if (form.currentState!.validate()) form.currentState!.save();
          }, child: Text(tr ? 'Uygula' : 'Apply')),
        ],
      ),
    );
    if (mounted && amount != null) setState(() => _customGrams = amount);
  }

  String _amountText(double n) => n < 0.01 ? '<0.01' : n.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');

  void _selectUnit(FoodItem item, bool grams) {
    if (grams == _byGram) return;
    setState(() {
      if (grams) {
        _customGrams = _qty * item.servingGrams;
      } else {
        _qty = _customGrams / item.servingGrams;
      }
      _byGram = grams;
    });
  }

  void _selectItem(FoodItem item) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_expandedId == item.id) {
        _expandedId = null;
      } else {
        _expandedId = item.id;
        _byGram = item.isOnlineResult;
        _qty = 1.0;
        _customGrams = item.servingGrams;
      }
    });
  }

  void _logItem(FoodItem item) {
    final tr = CaloraI18n.isTR(widget.state.region);
    final added = widget.state.addFoodMeal(
      food: item,
      slot: _slot,
      byGram: _byGram,
      qty: _qty,
      customGrams: _customGrams,
    );
    setState(() => _expandedId = null);
    showCaloraUndoPill(
      context,
      message: tr ? '✓ ${item.displayName(widget.state.region)} eklendi' : '✓ Added ${item.displayName(widget.state.region)}',
      undoLabel: tr ? 'Geri Al' : 'Undo',
      onUndo: () => widget.state.removeMeal(added.id),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tr = CaloraI18n.isTR(widget.state.region);
    final localItems = searchCatalog(_searchCtrl.text, widget.state.region, _category);
    final allowOnline = _category == FoodCategory.all && _searchCtrl.text.trim().length >= 2;
    final matching = allowOnline && _searchCtrl.text.trim() == _lastOnlineQuery;
    final allItems = [if (matching) ..._onlineResults, ...localItems];

    return Scaffold(
      backgroundColor: context.cBg,
      body: SafeArea(
        child: Column(
          children: [
            // Header with Back + Meal Photo Button
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
              child: Row(
                children: [
                  InkWell(
                    onTap: () => Navigator.of(context).pop(),
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: context.cSurface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: context.cBorder),
                      ),
                      child: Icon(Icons.arrow_back_rounded, size: 20, color: context.cInk),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr ? 'Besin & Öğün Ara' : 'Search Foods & Meals',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: context.cInk),
                        ),
                        Text(
                          tr
                              ? '${kFoodCatalog.length}+ TR, Avrupa & Global besin'
                              : '${kFoodCatalog.length}+ Global, EU & TR foods',
                          style: TextStyle(fontSize: 11.5, color: context.cInk2),
                        ),
                      ],
                    ),
                  ),
                  // Photo preview
                  InkWell(
                    onTap: () {
                      Navigator.of(context).pop();
                      widget.state.setTab(2);
                    },
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [CaloraColors.emerald, CaloraColors.emeraldDark]),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.center_focus_weak_rounded, color: Colors.white, size: 17),
                          const SizedBox(width: 5),
                          Text(
                            tr ? 'AI Tara' : 'AI Scan',
                            style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Search Input Box
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _searchCtrl,
                onChanged: (_) { _restartList(); setState(() {}); },
                onSubmitted: allowOnline ? (_) => _runOnlineSearch() : null,
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: context.cInk),
                decoration: InputDecoration(
                  hintText: tr ? 'Besin adı veya barkod numarası' : 'Food name or barcode number',
                  hintStyle: TextStyle(fontSize: 13, color: context.cInk3),
                  prefixIcon: Icon(Icons.search_rounded, color: context.cEmerald),
                  suffixIcon: _searchCtrl.text.isNotEmpty
                      ? Row(mainAxisSize: MainAxisSize.min, children: [
                          if (allowOnline) IconButton(
                            tooltip: tr ? 'Open Food Facts’te ara' : 'Search Open Food Facts',
                            onPressed: _searchingOnline && matching ? null : _runOnlineSearch,
                            icon: Icon(Icons.public_rounded, size: 19, color: context.cEmerald),
                          ),
                          IconButton(
                            icon: Icon(Icons.close_rounded, size: 18, color: context.cInk3),
                            onPressed: () {
                              _searchCtrl.clear();
                              _restartList();
                              setState(() => _onlineResults = []);
                            },
                          ),
                        ])
                      : null,
                  filled: true,
                  fillColor: context.cSurface,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: context.cBorder),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: context.cBorder),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: const BorderSide(color: CaloraColors.emerald, width: 1.6),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),

            // Meal Slot Selector
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: MealSlot.values.map((slot) {
                  final active = _slot == slot;
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _slot = slot);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: active ? CaloraColors.emerald : context.cSurface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: active ? CaloraColors.emerald : context.cBorder),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            mealSlotLabel(slot, widget.state.region),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: active ? Colors.white : context.cInk2,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 8),

            // Horizontal Category Filter Pills
            SizedBox(
              height: 36,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                scrollDirection: Axis.horizontal,
                itemCount: FoodCategory.values.length,
                separatorBuilder: (_, __) => const SizedBox(width: 6),
                itemBuilder: (_, idx) {
                  final cat = FoodCategory.values[idx];
                  final active = _category == cat;
                  return GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      _restartList();
                      setState(() => _category = cat);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: active ? context.cEmeraldSoft : context.cSurface,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: active ? CaloraColors.emerald : context.cBorder),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '${foodCategoryIcon(cat)} ${foodCategoryLabel(cat, widget.state.region)}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: active ? context.cEmerald : context.cInk,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),

            if (matching && _searchingOnline) const LinearProgressIndicator(minHeight: 2),
            if (matching && _cachedAt != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Text(tr
                    ? 'Bağlantı yok. ${_cachedAt!.day}.${_cachedAt!.month} tarihli kayıtlar gösteriliyor.'
                    : 'Offline results saved on ${_cachedAt!.month}/${_cachedAt!.day}.',
                    style: TextStyle(color: context.cAmber, fontSize: 12)),
              ),
            // Results List + OpenFoodFacts Live Global Search Footer
            if (allItems.isEmpty && !allowOnline)
              Expanded(child: Center(child: Text(
                tr ? 'Bu kategoride sonuç yok. Tümü filtresini dene.' : 'No matches. Try All.',
                style: TextStyle(fontSize: 13, color: context.cInk2))))
            else Expanded(
              child: ListView.builder(
                controller: _results,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                itemCount: allItems.length + (allowOnline ? 1 : 0),
                itemBuilder: (_, index) {
                  if (index == allItems.length) {
                    return Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: OutlinedButton.icon(
                        onPressed: _searchingOnline && matching ? null : _runOnlineSearch,
                        icon: _searchingOnline && matching
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.public_rounded, size: 18),
                        label: Text(
                          _searchingOnline && matching
                              ? (tr ? 'Open Food Facts’te aranıyor…' : 'Searching OpenFoodFacts...')
                              : (tr
                                  ? '"${_searchCtrl.text.trim()}" için Open Food Facts’te ara'
                                  : 'Search "${_searchCtrl.text.trim()}" on Open Food Facts'),
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: context.cEmerald,
                          side: const BorderSide(color: CaloraColors.emerald),
                          padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                      ),
                    );
                  }

                  final item = allItems[index];
                  final expanded = _expandedId == item.id;
                  final calc = item.computeMacros(byGram: _byGram, qty: _qty, customGrams: _customGrams);

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Container(
                      decoration: BoxDecoration(
                        color: context.cSurface,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: expanded ? CaloraColors.emerald : context.cBorder,
                          width: expanded ? 1.5 : 1,
                        ),
                      ),
                      child: Column(
                        children: [
                          InkWell(
                            onTap: () => _selectItem(item),
                            borderRadius: BorderRadius.circular(18),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Row(
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(color: context.cSurface2, borderRadius: BorderRadius.circular(12)),
                                    alignment: Alignment.center,
                                    child: Text(item.icon, style: const TextStyle(fontSize: 20)),
                                  ),
                                  const SizedBox(width: 11),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.displayName(widget.state.region),
                                          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: context.cInk),
                                          maxLines: expanded ? null : 2,
                                          overflow: expanded ? null : TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          item.isOnlineResult
                                              ? 'Open Food Facts • 100 ${item.measure}'
                                              : '1 ${item.displayUnit(widget.state.region)} (${item.servingGrams.round()}g) • P ${item.protein.toStringAsFixed(1)}g',
                                          style: TextStyle(fontSize: 11.5, color: context.cInk2),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        '${item.kcal.round()}',
                                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: context.cEmerald),
                                      ),
                                      Text('kcal', style: TextStyle(fontSize: 11, color: context.cInk3)),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),

                          // Expandable Portion / Gram Picker
                          if (expanded)
                            Container(
                              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                              child: Column(
                                children: [
                                  Divider(color: context.cBorder, height: 14),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: _UnitSwitchBtn(
                                          label: item.displayUnit(widget.state.region),
                                          active: !_byGram,
                                          onTap: () => _selectUnit(item, false),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: _UnitSwitchBtn(
                                          label: item.measure == 'ml' ? 'ml' : tr ? 'Gram (g)' : 'Grams (g)',
                                          active: _byGram,
                                          onTap: () => _selectUnit(item, true),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      _StepCircleBtn(
                                        icon: Icons.remove_rounded,
                                        onTap: () {
                                          HapticFeedback.selectionClick();
                                          setState(() {
                                            if (_byGram) {
                                              _customGrams = (_customGrams - 25).clamp(0.1, 10000);
                                            } else {
                                              _qty = _qty > 0.5 ? _qty - 0.5 : _qty;
                                            }
                                          });
                                        },
                                      ),
                                      Expanded(
                                        child: Column(
                                          children: [
                                            if (_byGram)
                                              TextButton.icon(
                                                onPressed: () => _editAmount(item),
                                                icon: const Icon(Icons.edit_outlined, size: 15),
                                                label: Text('${_amountText(_customGrams)} ${item.measure}',
                                                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: context.cInk)),
                                              )
                                            else
                                              Text('${_amountText(_qty)} ${item.displayUnit(widget.state.region)}',
                                                textAlign: TextAlign.center,
                                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: context.cInk)),
                                            Text(
                                              item.hasMacros
                                                ? '${calc.kcal} kcal • P ${calc.p}g • K ${calc.c}g • Y ${calc.f}g'
                                                : '${calc.kcal} kcal • ${tr ? "Eksik makro bilgisi" : "Incomplete macros"}',
                                              textAlign: TextAlign.center,
                                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: context.cEmerald),
                                            ),
                                          ],
                                        ),
                                      ),
                                      _StepCircleBtn(
                                        icon: Icons.add_rounded,
                                        onTap: () {
                                          HapticFeedback.selectionClick();
                                          setState(() {
                                            if (_byGram) {
                                              _customGrams = (_customGrams + 25).clamp(0.1, 10000);
                                            } else {
                                              _qty = _qty + 0.5 <= 15 ? _qty + 0.5 : _qty;
                                            }
                                          });
                                        },
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  SizedBox(
                                    width: double.infinity,
                                    child: ElevatedButton(
                                      onPressed: () => _logItem(item),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: CaloraColors.emerald,
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(vertical: 12),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                      ),
                                      child: Text(
                                        '${mealSlotAddCta(_slot, widget.state.region)} (+${calc.kcal} kcal)',
                                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UnitSwitchBtn extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _UnitSwitchBtn({required this.label, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7),
        decoration: BoxDecoration(
          color: active ? context.cEmeraldSoft : context.cSurface2,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: active ? CaloraColors.emerald : Colors.transparent),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: active ? context.cEmerald : context.cInk2),
        ),
      ),
    );
  }
}

class _StepCircleBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _StepCircleBtn({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(color: context.cSurface2, borderRadius: BorderRadius.circular(12)),
        child: Icon(icon, size: 20, color: context.cInk),
      ),
    );
  }
}
