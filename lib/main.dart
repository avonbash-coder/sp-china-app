import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_config.dart';
import 'services/supabase_service.dart';
import 'widgets/client_calc_modal.dart';
import 'widgets/order_form_modal.dart';
import 'widgets/rshb_webview_modal.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (AppConfig.supabaseUrl.isNotEmpty && AppConfig.supabaseAnonKey.isNotEmpty) {
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      anonKey: AppConfig.supabaseAnonKey,
    );
  }
  runApp(const SpChinaApp());
}

class SpChinaApp extends StatelessWidget {
  const SpChinaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'СП Китай · Стерлитамак',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: AppConfig.bgDark,
        cardColor: AppConfig.cardDark,
        colorScheme: const ColorScheme.dark(
          primary: AppConfig.gradStart,
          secondary: AppConfig.gradEnd,
          surface: AppConfig.cardDark,
        ),
      ),
      home: const MainShellScreen(),
    );
  }
}

class MainShellScreen extends StatefulWidget {
  const MainShellScreen({super.key});

  @override
  State<MainShellScreen> createState() => _MainShellScreenState();
}

class _MainShellScreenState extends State<MainShellScreen> {
  int _tabIndex = 0;
  bool _isClientMode = false;
  bool _isLoading = true;

  // Курсы и настройки
  double _cnyRate = 13.1767;
  double _usdRate = 90.91;
  double _kztRate = 0.185;
  String _rshbUrl = 'https://rshb.ru';
  double _chinaKzRateKzt = 1850;
  double _defaultCommPct = 15;
  double _minCommRub = 50;
  double _lastClientCalcRub = 0.0;

  // Калькулятор 4 валют
  final _rubCalcCtrl = TextEditingController(text: '1000');
  final _cnyCalcCtrl = TextEditingController();
  final _usdCalcCtrl = TextEditingController();
  final _kztCalcCtrl = TextEditingController();
  final _searchCtrl = TextEditingController();

  // Данные из облака Supabase
  List<Map<String, dynamic>> _clients = [];
  List<Map<String, dynamic>> _purchases = [];
  List<Map<String, dynamic>> _orders = [];

  // Состояние разделов Закупки и Счета
  Map<String, dynamic>? _openedPurchase;
  String? _billPurchaseId;
  String? _billClientId;
  final _packRubCtrl = TextEditingController(text: '50');

  @override
  void initState() {
    super.initState();
    _recalcFromRub(1000);
    _loadAllData();
  }

  Future<void> _loadAllData() async {
    setState(() => _isLoading = true);
    try {
      final settings = await SupabaseService.getSettings();
      final archive = await SupabaseService.getRatesArchive();
      final clients = await SupabaseService.getClients();
      final purchases = await SupabaseService.getPurchases();
      final orders = await SupabaseService.getOrderItems();

      if (!mounted) return;
      setState(() {
        _rshbUrl = settings['rshb_url']?.toString() ?? _rshbUrl;
        _chinaKzRateKzt = ((settings['china_kz_rate_kzt'] ?? 1850) as num).toDouble();
        _defaultCommPct = ((settings['default_commission_pct'] ?? 15) as num).toDouble();
        _minCommRub = ((settings['min_commission_rub'] ?? 50) as num).toDouble();

        if (archive.isNotEmpty) {
          _cnyRate = ((archive.first['cny_rub'] ?? _cnyRate) as num).toDouble();
          _usdRate = ((archive.first['usd_rub'] ?? _usdRate) as num).toDouble();
          _kztRate = ((archive.first['kzt_rub'] ?? _kztRate) as num).toDouble();
        }

        _clients = clients;
        _purchases = purchases;
        _orders = orders;

        if (_openedPurchase != null) {
          _openedPurchase = _purchases.firstWhere(
            (p) => p['id'] == _openedPurchase!['id'],
            orElse: () => _purchases.isNotEmpty ? _purchases.first : {},
          );
          if (_openedPurchase!.isEmpty) _openedPurchase = null;
        }
        _billPurchaseId ??= _purchases.isNotEmpty ? _purchases.first['id'].toString() : null;
        _billClientId ??= _clients.isNotEmpty ? _clients.first['id'].toString() : null;
        _recalcFromRub(double.tryParse(_rubCalcCtrl.text.replaceAll(',', '.')) ?? 1000);
      });
    } catch (_) {
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _recalcFromRub(double rub) {
    _cnyCalcCtrl.text = (rub / _cnyRate).toStringAsFixed(2);
    _usdCalcCtrl.text = (rub / _usdRate).toStringAsFixed(2);
    _kztCalcCtrl.text = (rub / _kztRate).toStringAsFixed(2);
  }

  void _openOrderModal([Map<String, dynamic>? item]) {
    showDialog(
      context: context,
      builder: (_) => OrderFormModal(
        purchases: _purchases,
        clients: _clients,
        cnyRate: _cnyRate,
        existingItem: item,
        onSaved: _loadAllData,
      ),
    );
  }

  void _openRshbBrowser() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => RshbWebviewModal(
          url: _rshbUrl,
          currentCny: _cnyRate,
          currentUsd: _usdRate,
          currentKzt: _kztRate,
          onApplyRates: (cny, usd, kzt) async {
            setState(() {
              _cnyRate = cny;
              _usdRate = usd;
              _kztRate = kzt;
              _recalcFromRub(double.tryParse(_rubCalcCtrl.text.replaceAll(',', '.')) ?? 1000);
            });
            await SupabaseService.saveRateSnapshot(cny: cny, usd: usd, kzt: kzt);
          },
        ),
      ),
    );
  }

  void _editSingleRate(String title, double currentVal, Function(double) onSave) {
    final ctrl = TextEditingController(text: currentVal.toString());
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppConfig.cardDark,
        title: Text('Курс $title', style: const TextStyle(color: Colors.white, fontSize: 16)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
          decoration: InputDecoration(
            filled: true,
            fillColor: AppConfig.fieldDark,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Отмена')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppConfig.gradStart),
            onPressed: () async {
              final v = double.tryParse(ctrl.text.replaceAll(',', '.')) ?? currentVal;
              onSave(v);
              Navigator.pop(context);
              await SupabaseService.saveRateSnapshot(cny: _cnyRate, usd: _usdRate, kzt: _kztRate);
            },
            child: const Text('Сохранить', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppConfig.bgDark,
      body: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator(color: AppConfig.gradStart))
            : RefreshIndicator(
                color: AppConfig.gradStart,
                onRefresh: _loadAllData,
                child: IndexedStack(
                  index: _tabIndex,
                  children: [
                    _buildHomeTab(),
                    _buildPurchasesTab(),
                    _buildClientsTab(),
                    _buildBillsTab(),
                    _buildMoreTab(),
                  ],
                ),
              ),
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: AppConfig.cardDark,
          border: Border(top: BorderSide(color: AppConfig.borderDark)),
        ),
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _navBtn(0, Icons.home_rounded, 'Главная'),
            _navBtn(1, Icons.inventory_2_outlined, 'Закупки'),
            GestureDetector(
              onTap: () => _openOrderModal(),
              child: Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AppConfig.brandGradient,
                ),
                child: const Icon(Icons.add, color: Colors.white, size: 28),
              ),
            ),
            _navBtn(2, Icons.people_outline, 'Клиенты'),
            _navBtn(3, Icons.receipt_long_outlined, 'Счета'),
            _navBtn(4, Icons.grid_view_rounded, 'Ещё'),
          ],
        ),
      ),
    );
  }

  Widget _navBtn(int index, IconData icon, String label) {
    final active = _tabIndex == index;
    return GestureDetector(
      onTap: () => setState(() => _tabIndex = index),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: active ? AppConfig.gradStart : AppConfig.textSecondary, size: 22),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              color: active ? Colors.white : AppConfig.textSecondary,
              fontSize: 10,
              fontWeight: active ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  // ==================== 1. ГЛАВНАЯ ====================
  Widget _buildHomeTab() {
    final q = _searchCtrl.text.trim().toLowerCase();
    final filteredOrders = q.isEmpty
        ? _orders
        : _orders.where((o) {
            final t = (o['title_ru'] ?? '').toString().toLowerCase();
final tr = (o['china_track'] ?? '').toString().toLowerCase();
return t.contains(q) || tr.contains(q);
}).toList();
return ListView(
padding: const EdgeInsets.all(14),
children: [
// Градиентная шапка
Container(
padding: const EdgeInsets.all(16),
decoration: BoxDecoration(
gradient: AppConfig.brandGradient,
borderRadius: BorderRadius.circular(18),
),
child: Column(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
Row(
mainAxisAlignment: MainAxisAlignment.spaceBetween,
children: [
const Text(
'Добрый вечер, Гульдар!',
style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
),
GestureDetector(
onTap: () => setState(() => _isClientMode = !_isClientMode),
child: Container(
padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
decoration: BoxDecoration(
color: Colors.black.withOpacity(0.28),
borderRadius: BorderRadius.circular(20),
),
child: Text(
_isClientMode ? 'Режим: Клиент' : 'Организатор · Стерлитамак',
style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
),
),
),
],
),
const SizedBox(height: 12),
TextField(
controller: searchCtrl,
onChanged: () => setState(() {}),
style: const TextStyle(color: Colors.white, fontSize: 13),
decoration: InputDecoration(
hintText: 'Поиск по товару, клиенту, трек-номеру...',
hintStyle: const TextStyle(color: AppConfig.textSecondary, fontSize: 13),
prefixIcon: const Icon(Icons.search, color: AppConfig.textSecondary, size: 20),
filled: true,
fillColor: AppConfig.fieldDark,
contentPadding: const EdgeInsets.symmetric(vertical: 10),
border: OutlineInputBorder(
borderRadius: BorderRadius.circular(12),
borderSide: BorderSide.none,
),
),
),
],
),
),
const SizedBox(height: 12),
// Кнопка + Новый заказ из Pinduoduo
if (!_isClientMode)
InkWell(
onTap: () => _openOrderModal(),
borderRadius: BorderRadius.circular(14),
child: Container(
padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
decoration: BoxDecoration(
gradient: AppConfig.brandGradient,
borderRadius: BorderRadius.circular(14),
),
child: const Row(
mainAxisAlignment: MainAxisAlignment.center,
children: [
Icon(Icons.add_photo_alternate_outlined, color: Colors.white),
SizedBox(width: 8),
Text(
'+ Новый заказ из Pinduoduo (ИИ-скриншот)',
style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
),
],
),
),
),
const SizedBox(height: 12),
// 3 карточки курсов валют
Row(
children: [
_rateCard('CNY / RUB', _cnyRate, (v) => setState(() {
_cnyRate = v;
_recalcFromRub(double.tryParse(_rubCalcCtrl.text) ?? 1000);
})),
const SizedBox(width: 8),
_rateCard('USD / RUB', _usdRate, (v) => setState(() {
_usdRate = v;
_recalcFromRub(double.tryParse(_rubCalcCtrl.text) ?? 1000);
})),
const SizedBox(width: 8),
_rateCard('KZT / RUB', _kztRate, (v) => setState(() {
_kztRate = v;
_recalcFromRub(double.tryParse(_rubCalcCtrl.text) ?? 1000);
})),
],
),
const SizedBox(height: 8),
// Редактируемая ссылка на РСХБ
Container(
padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
decoration: BoxDecoration(
color: AppConfig.cardDark,
borderRadius: BorderRadius.circular(12),
border: Border.all(color: AppConfig.borderDark),
),
child: Row(
children: [
Expanded(
child: GestureDetector(
onTap: _openRshbBrowser,
child: const Row(
children: [
Icon(Icons.account_balance_outlined, color: AppConfig.gradStart, size: 18),
SizedBox(width: 8),
Expanded(
child: Text(
'Курс продажи по картам РСХБ ↗',
style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
),
),
],
),
),
),
IconButton(
icon: const Icon(Icons.edit_outlined, color: AppConfig.textSecondary, size: 18),
constraints: const BoxConstraints(),
padding: EdgeInsets.zero,
onPressed: () {
final urlCtrl = TextEditingController(text: rshbUrl);
showDialog(
context: context,
builder: () => AlertDialog(
backgroundColor: AppConfig.cardDark,
title: const Text('Ссылка на курсы РСХБ', style: TextStyle(color: Colors.white, fontSize: 15)),
content: TextField(
controller: urlCtrl,
style: const TextStyle(color: Colors.white, fontSize: 12),
decoration: InputDecoration(filled: true, fillColor: AppConfig.fieldDark),
),
actions: [
TextButton(onPressed: () => Navigator.pop(context), child: const Text('Отмена')),
ElevatedButton(
style: ElevatedButton.styleFrom(backgroundColor: AppConfig.gradStart),
onPressed: () async {
setState(() => _rshbUrl = urlCtrl.text.trim());
Navigator.pop(context);
await SupabaseService.updateSettings({'rshb_url': _rshbUrl});
},
child: const Text('Сохранить', style: TextStyle(color: Colors.white)),
),
],
),
);
},
),
],
),
),
const SizedBox(height: 12),
// Калькулятор 4 валют
Container(
padding: const EdgeInsets.all(12),
decoration: BoxDecoration(
color: AppConfig.cardDark,
borderRadius: BorderRadius.circular(14),
border: Border.all(color: AppConfig.borderDark),
),
child: Column(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
const Text('КАЛЬКУЛЯТОР 4 ВАЛЮТ',
style: TextStyle(color: AppConfig.textSecondary, fontSize: 11, fontWeight: FontWeight.bold)),
const SizedBox(height: 8),
Row(
children: [
Expanded(
child: _calcBox('Рубль (₽)', _rubCalcCtrl, (v) {
_recalcFromRub(v);
}),
),
const SizedBox(width: 8),
Expanded(
child: _calcBox('Юань (¥)', _cnyCalcCtrl, (v) {
final rub = v * _cnyRate;
_rubCalcCtrl.text = rub.toStringAsFixed(2);
_usdCalcCtrl.text = (rub / _usdRate).toStringAsFixed(2);
_kztCalcCtrl.text = (rub / _kztRate).toStringAsFixed(2);
}),
),
],
),
const SizedBox(height: 8),
Row(
children: [
Expanded(
child: _calcBox('Тенге (₸)', _kztCalcCtrl, (v) {
final rub = v * _kztRate;
_rubCalcCtrl.text = rub.toStringAsFixed(2);
_cnyCalcCtrl.text = (rub / _cnyRate).toStringAsFixed(2);
_usdCalcCtrl.text = (rub / _usdRate).toStringAsFixed(2);
}),
),
const SizedBox(width: 8),
Expanded(
child: _calcBox('Доллар (\$)', _usdCalcCtrl, (v) {
final rub = v * _usdRate;
_rubCalcCtrl.text = rub.toStringAsFixed(2);
_cnyCalcCtrl.text = (rub / _cnyRate).toStringAsFixed(2);
_kztCalcCtrl.text = (rub / _kztRate).toStringAsFixed(2);
}),
),
],
),
],
),
),
const SizedBox(height: 12),
// Кнопка модального окна быстрого расчёта для клиента
InkWell(
onTap: () {
showDialog(
context: context,
builder: (_) => ClientCalcModal(
cnyRate: _cnyRate,
kztRate: _kztRate,
chinaKzRateKzt: _chinaKzRateKzt,
defaultCommPct: _defaultCommPct,
minCommRub: _minCommRub,
onCalculated: (total) => setState(() => _lastClientCalcRub = total),
),
);
},
borderRadius: BorderRadius.circular(14),
child: Container(
padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
decoration: BoxDecoration(
gradient: AppConfig.brandGradient,
borderRadius: BorderRadius.circular(14),
),
child: Row(
mainAxisAlignment: MainAxisAlignment.spaceBetween,
children: [
const Flexible(
child: Text(
'+ Быстрый расчёт итоговой цены для клиента',
style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
),
),
if (_lastClientCalcRub > 0)
Container(
padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
decoration: BoxDecoration(
color: Colors.black.withOpacity(0.3),
borderRadius: BorderRadius.circular(8),
),
child: Text(
'${AppConfig.formatMoney(_lastClientCalcRub)} ₽',
style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
),
),
],
),
),
),
const SizedBox(height: 16),
const Text('ПОСЛЕДНИЕ ЗАКАЗЫ',
style: TextStyle(color: AppConfig.textSecondary, fontSize: 11, fontWeight: FontWeight.bold)),
const SizedBox(height: 8),
if (filteredOrders.isEmpty)
Container(
padding: const EdgeInsets.all(20),
decoration: BoxDecoration(
color: AppConfig.cardDark,
borderRadius: BorderRadius.circular(14),
border: Border.all(color: AppConfig.borderDark),
),
alignment: Alignment.center,
child: const Text(
'Заказов пока нет — нажмите «+ Новый заказ»',
style: TextStyle(color: AppConfig.textSecondary, fontSize: 13),
),
)
else
...filteredOrders.take(10).map(_orderTile),
],
);
}
Widget rateCard(String label, double val, Function(double) onSave) {
return Expanded(
child: Container(
padding: const EdgeInsets.all(10),
decoration: BoxDecoration(
color: AppConfig.cardDark,
borderRadius: BorderRadius.circular(12),
border: Border.all(color: AppConfig.borderDark),
),
child: Column(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
Text(label, style: const TextStyle(color: AppConfig.textSecondary, fontSize: 10)),
const SizedBox(height: 4),
GestureDetector(
onTap: () => editSingleRate(label, val, onSave),
child: Text(
'${val.toString().replaceAll('.', ',')} ₽',
style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
),
),
const SizedBox(height: 4),
GestureDetector(
onTap: () async {
final arch = await SupabaseService.getRatesArchive();
if (!mounted) return;
showDialog(
context: context,
builder: () => AlertDialog(
backgroundColor: AppConfig.cardDark,
title: const Text('Архив курсов', style: TextStyle(color: Colors.white, fontSize: 16)),
content: SizedBox(
width: double.maxFinite,
height: 240,
child: arch.isEmpty
? const Center(child: Text('Архив пуст', style: TextStyle(color: AppConfig.textSecondary)))
: ListView.builder(
itemCount: arch.length,
itemBuilder: (, i) {
final r = arch[i];
return ListTile(
dense: true,
title: Text('${r['rate_date']}', style: const TextStyle(color: Colors.white)),
subtitle: Text(
'CNY: ${r['cny_rub']} · USD: ${r['usd_rub']} · KZT: ${r['kzt_rub']}',
style: const TextStyle(color: AppConfig.textSecondary, fontSize: 12),
),
);
},
),
),
actions: [
TextButton(onPressed: () => Navigator.pop(context), child: const Text('Закрыть')),
],
),
);
},
child: const Text(
'архив курсов',
style: TextStyle(color: AppConfig.gradStart, fontSize: 10, decoration: TextDecoration.underline),
),
),
],
),
),
);
}
Widget _calcBox(String label, TextEditingController ctrl, Function(double) onChanged) {
return TextField(
controller: ctrl,
keyboardType: const TextInputType.numberWithOptions(decimal: true),
style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
onChanged: (txt) {
final v = double.tryParse(txt.replaceAll(',', '.')) ?? 0.0;
onChanged(v);
},
decoration: InputDecoration(
labelText: label,
labelStyle: const TextStyle(color: AppConfig.textSecondary, fontSize: 11),
filled: true,
fillColor: AppConfig.fieldDark,
contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
),
);
}
Widget _orderTile(Map<String, dynamic> item) {
final client = _clients.firstWhere(
(c) => c['id'].toString() == item['client_id']?.toString(),
orElse: () => {'name': 'Без клиента'},
);
final weight = ((item['weight_kg'] ?? 0) as num).toDouble();
final locked = item['weight_locked'] == true;
final rub = ((item['price_rub_fixed'] ?? 0) as num).toDouble();
return GestureDetector(
onTap: _isClientMode ? null : () => _openOrderModal(item),
child: Container(
margin: const EdgeInsets.only(bottom: 8),
padding: const EdgeInsets.all(12),
decoration: BoxDecoration(
color: AppConfig.cardDark,
borderRadius: BorderRadius.circular(14),
border: Border.all(color: AppConfig.borderDark),
),
child: Row(
children: [
Container(
width: 46,
height: 46,
decoration: BoxDecoration(
color: AppConfig.fieldDark,
borderRadius: BorderRadius.circular(10),
),
child: item['photo_url'] != null && item['photo_url'].toString().isNotEmpty
? ClipRRect(
borderRadius: BorderRadius.circular(10),
child: Image.network(item['photo_url'], fit: BoxFit.cover),
)
: const Icon(Icons.shopping_bag_outlined, color: AppConfig.gradStart),
),
const SizedBox(width: 10),
Expanded(
child: Column(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
Text(
'${item['title_ru']} (${item['qty'] ?? 1} шт.)',
style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
maxLines: 1,
overflow: TextOverflow.ellipsis,
),
const SizedBox(height: 3),
Text(
'Клиент: ${client['name']} · ${AppConfig.formatMoney(rub)} ₽',
style: const TextStyle(color: AppConfig.textSecondary, fontSize: 11),
),
if (weight > 0)
Text(
'Вес: ${weight.toStringAsFixed(2)} кг ${locked ? "🔒" : ""}',
style: const TextStyle(color: AppConfig.successGreen, fontSize: 11),
),
],
),
),
if (!_isClientMode) const Icon(Icons.edit_outlined, color: AppConfig.textSecondary, size: 18),
],
),
),
);
}
// ==================== 2. ЗАКУПКИ (2 УРОВНЯ) ====================
Widget _buildPurchasesTab() {
if (_openedPurchase != null) {
return _buildSinglePurchaseScreen(_openedPurchase!);
}
return ListView(
padding: const EdgeInsets.all(14),
children: [
Row(
mainAxisAlignment: MainAxisAlignment.spaceBetween,
children: [
const Text('Закупки (СП)', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
if (!_isClientMode)
InkWell(
onTap: _showCreatePurchaseDialog,
borderRadius: BorderRadius.circular(10),
child: Container(
padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
decoration: BoxDecoration(
gradient: AppConfig.brandGradient,
borderRadius: BorderRadius.circular(10),
),
child: const Text('+ Новый закуп', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
),
),
],
),
const SizedBox(height: 12),
if (_purchases.isEmpty)
Container(
padding: const EdgeInsets.all(24),
decoration: BoxDecoration(color: AppConfig.cardDark, borderRadius: BorderRadius.circular(14)),
alignment: Alignment.center,
child: const Text('Закупок пока нет — нажмите «+ Новый закуп»', style: TextStyle(color: AppConfig.textSecondary)),
)
else
..._purchases.map((p) {
final pItems = _orders.where((o) => o['purchase_id'] == p['id']).toList();
final totalWeight = pItems.fold(0, (sum, e) => sum + ((e['weight_kg'] ?? 0) as num).toDouble());
return GestureDetector(
onTap: () => setState(() => _openedPurchase = p),
child: Container(
margin: const EdgeInsets.only(bottom: 10),
padding: const EdgeInsets.all(14),
decoration: BoxDecoration(
color: AppConfig.cardDark,
borderRadius: BorderRadius.circular(14),
border: Border.all(color: AppConfig.borderDark),
),
child: Column(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
Row(
mainAxisAlignment: MainAxisAlignment.spaceBetween,
children: [
Text('${p['title']} · ${p['kz_city']} → Стерлитамак',
style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
const Icon(Icons.chevron_right, color: AppConfig.gradStart),
],
),
const SizedBox(height: 6),
Text(
'Товаров: ${pItems.length} шт. · Общий вес: ${totalWeight.toStringAsFixed(2)} кг',
style: const TextStyle(color: AppConfig.textSecondary, fontSize: 12),
),
],
),
),
);
}),
],
);
}
void _showCreatePurchaseDialog() {
final titleCtrl = TextEditingController(text: 'СП-${48 + purchases.length}');
String city = 'Костанай';
showDialog(
context: context,
builder: () => StatefulBuilder(
builder: (ctx, setSt) => AlertDialog(
backgroundColor: AppConfig.cardDark,
title: const Text('Создание нового закупа', style: TextStyle(color: Colors.white, fontSize: 16)),
content: Column(
mainAxisSize: MainAxisSize.min,
children: [
TextField(
controller: titleCtrl,
style: const TextStyle(color: Colors.white),
decoration: InputDecoration(
labelText: 'Название партии (например СП-49)',
filled: true,
fillColor: AppConfig.fieldDark,
),
),
const SizedBox(height: 10),
DropdownButtonFormField(
value: city,
dropdownColor: AppConfig.cardDark,
style: const TextStyle(color: Colors.white),
decoration: InputDecoration(labelText: 'Склад в Казахстане', filled: true, fillColor: AppConfig.fieldDark),
items: AppConfig.luchTariffs.keys.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
onChanged: (v) => setSt(() => city = v ?? 'Костанай'),
),
],
),
actions: [
TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
ElevatedButton(
style: ElevatedButton.styleFrom(backgroundColor: AppConfig.gradStart),
onPressed: () async {
Navigator.pop(ctx);
await SupabaseService.addPurchase({'title': titleCtrl.text.trim(), 'kz_city': city});
await _loadAllData();
},
child: const Text('Создать', style: TextStyle(color: Colors.white)),
),
],
),
),
);
}
Widget _buildSinglePurchaseScreen(Map<String, dynamic> purchase) {
final pItems = _orders.where((o) => o['purchase_id'] == purchase['id']).toList();
final totalWeight = pItems.fold(0, (sum, e) => sum + ((e['weight_kg'] ?? 0) as num).toDouble());
final vol = ((purchase['box_volume_m3'] ?? 0.06) as num).toDouble();
final decl = (purchase['declared_value_rub'] ?? 3000) as int;
final extra = ((purchase['extra_services_rub'] ?? 0) as num).toDouble();
final ins = AppConfig.calcLuchInsurance(decl);
return ListView(
padding: const EdgeInsets.all(14),
children: [
Row(
children: [
IconButton(
icon: const Icon(Icons.arrow_back, color: Colors.white),
onPressed: () => setState(() => _openedPurchase = null),
),
Expanded(
child: Text(
'${purchase['title']} (${purchase['kz_city']} → Стерлитамак)',
style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
),
),
],
),
Container(
padding: const EdgeInsets.all(12),
decoration: BoxDecoration(
color: AppConfig.cardDark,
borderRadius: BorderRadius.circular(14),
border: Border.all(color: AppConfig.borderDark),
),
child: Column(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
const Text('ОБЩИЕ ПАРАМЕТРЫ КОРОБКИ НА ВСЮ СП',
style: TextStyle(color: AppConfig.gradStart, fontSize: 11, fontWeight: FontWeight.bold)),
const SizedBox(height: 6),
Text('Вес из товаров: ${totalWeight.toStringAsFixed(2)} кг · Объём: ${vol.toStringAsFixed(3)} м³',
style: const TextStyle(color: Colors.white, fontSize: 12)),
Text('Объявл. стоимость: $decl ₽ (страховка: $ins ₽) · Допуслуги: ${extra.toStringAsFixed(0)} ₽',
style: const TextStyle(color: AppConfig.textSecondary, fontSize: 12)),
if (!_isClientMode)
TextButton.icon(
onPressed: () => _editPurchaseParams(purchase),
icon: const Icon(Icons.edit, size: 16, color: AppConfig.gradStart),
label: const Text('Изменить объём, страховку и допуслуги',
style: TextStyle(color: AppConfig.gradStart, fontSize: 12)),
),
],
),
),
const SizedBox(height: 12),
Text('ТОВАРЫ ЗАКУПКИ (${pItems.length})',
style: const TextStyle(color: AppConfig.textSecondary, fontSize: 11, fontWeight: FontWeight.bold)),
const SizedBox(height: 8),
...pItems.map((item) => _purchaseItemCard(item)),
],
);
}
void _editPurchaseParams(Map<String, dynamic> purchase) {
final lCtrl = TextEditingController(text: (purchase['box_length_cm'] ?? 50).toString());
final wCtrl = TextEditingController(text: (purchase['box_width_cm'] ?? 40).toString());
final hCtrl = TextEditingController(text: (purchase['box_height_cm'] ?? 30).toString());
final declCtrl = TextEditingController(text: (purchase['declared_value_rub'] ?? 3000).toString());
final extraCtrl = TextEditingController(text: (purchase['extra_services_rub'] ?? 0).toString());
showDialog(
context: context,
builder: (_) => AlertDialog(
backgroundColor: AppConfig.cardDark,
title: const Text('Параметры коробки СП', style: TextStyle(color: Colors.white, fontSize: 16)),
content: SingleChildScrollView(
child: Column(
mainAxisSize: MainAxisSize.min,
children: [
Row(
children: [
Expanded(child: _smallField('Длина см', lCtrl)),
const SizedBox(width: 6),
Expanded(child: _smallField('Ширина см', wCtrl)),
const SizedBox(width: 6),
Expanded(child: _smallField('Высота см', hCtrl)),
],
),
const SizedBox(height: 10),
_smallField('Объявл. стоимость (целое, от 3000 ₽)', declCtrl),
const SizedBox(height: 10),
_smallField('Допуслуги (на всю СП, ₽)', extraCtrl),
],
),
),
actions: [
TextButton(onPressed: () => Navigator.pop(context), child: const Text('Отмена')),
ElevatedButton(
style: ElevatedButton.styleFrom(backgroundColor: AppConfig.gradStart),
onPressed: () async {
final l = double.tryParse(lCtrl.text) ?? 50;
final w = double.tryParse(wCtrl.text) ?? 40;
final h = double.tryParse(hCtrl.text) ?? 30;
final volM3 = (l * w * h) / 1000000.0;
int decl = int.tryParse(declCtrl.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 3000;
if (decl < 3000) decl = 3000;
final extra = double.tryParse(extraCtrl.text.replaceAll(',', '.')) ?? 0.0;
Navigator.pop(context);
await SupabaseService.updatePurchase(purchase['id'].toString(), {
'box_length_cm': l,
'box_width_cm': w,
'box_height_cm': h,
'box_volume_m3': volM3,
'declared_value_rub': decl,
'extra_services_rub': extra,
});
await _loadAllData();
},
child: const Text('Сохранить', style: TextStyle(color: Colors.white)),
),
],
),
);
}
Widget _smallField(String label, TextEditingController ctrl) {
return TextField(
controller: ctrl,
keyboardType: TextInputType.number,
style: const TextStyle(color: Colors.white, fontSize: 13),
decoration: InputDecoration(
labelText: label,
labelStyle: const TextStyle(color: AppConfig.textSecondary, fontSize: 11),
filled: true,
fillColor: AppConfig.fieldDark,
),
);
}
Widget _purchaseItemCard(Map<String, dynamic> item) {
final status = item['status']?.toString() ?? 'china_warehouse';
final locked = item['weight_locked'] == true;
final weight = ((item['weight_kg'] ?? 0) as num).toDouble();
const statuses = {
'china_warehouse': '1. Склад Китая',
'in_transit_kz': '2. В пути в РК',
'kostanay_weighed': '3. В Костанае (взвешен)',
'sent_luch': '4. В ТК «Луч»',
'ready_pickup': '5. Готово к выдаче',
};
return Container(
margin: const EdgeInsets.only(bottom: 8),
padding: const EdgeInsets.all(12),
decoration: BoxDecoration(
color: AppConfig.cardDark,
borderRadius: BorderRadius.circular(12),
border: Border.all(color: AppConfig.borderDark),
),
child: Column(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
Row(
mainAxisAlignment: MainAxisAlignment.spaceBetween,
children: [
Expanded(
child: GestureDetector(
onTap: _isClientMode ? null : () => _openOrderModal(item),
child: Text(
'${item['title_ru']} (${item['qty'] ?? 1} шт.)',
style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
),
),
),
if (!_isClientMode)
IconButton(
icon: Icon(locked ? Icons.lock : Icons.lock_open,
color: locked ? AppConfig.warningAmber : AppConfig.textSecondary, size: 18),
onPressed: () async {
if (locked) {
await SupabaseService.updateOrderItem(item['id'].toString(), {'weight_locked': false});
await loadAllData();
} else {
final wCtrl = TextEditingController(text: weight.toString());
showDialog(
context: context,
builder: () => AlertDialog(
backgroundColor: AppConfig.cardDark,
title: const Text('Взвешивание в Костанае (кг)', style: TextStyle(color: Colors.white, fontSize: 15)),
content: TextField(
controller: wCtrl,
keyboardType: const TextInputType.numberWithOptions(decimal: true),
style: const TextStyle(color: Colors.white, fontSize: 16),
decoration: InputDecoration(filled: true, fillColor: AppConfig.fieldDark),
),
actions: [
ElevatedButton(
style: ElevatedButton.styleFrom(backgroundColor: AppConfig.gradStart),
onPressed: () async {
final w = double.tryParse(wCtrl.text.replaceAll(',', '.')) ?? weight;
Navigator.pop(context);
await SupabaseService.updateOrderItem(item['id'].toString(), {
'weight_kg': w,
'weight_locked': true,
'status': 'kostanay_weighed',
});
await _loadAllData();
},
child: const Text('Зафиксировать вес 🔒', style: TextStyle(color: Colors.white)),
),
],
),
);
}
},
),
],
),
Text('Вес: ${weight.toStringAsFixed(2)} кг · Статус: ${statuses[status] ?? status}',
style: const TextStyle(color: AppConfig.textSecondary, fontSize: 11)),
if (!isClientMode)
Wrap(
spacing: 6,
children: statuses.entries.map((e) {
final sel = e.key == status;
return ChoiceChip(
label: Text(e.value.split('.').first, style: const TextStyle(fontSize: 10)),
selected: sel,
selectedColor: AppConfig.gradStart,
onSelected: () async {
await SupabaseService.updateOrderItem(item['id'].toString(), {'status': e.key});
await _loadAllData();
},
);
}).toList(),
),
],
),
);
}
// ==================== 3. КЛИЕНТЫ ====================
Widget _buildClientsTab() {
return ListView(
padding: const EdgeInsets.all(14),
children: [
Row(
mainAxisAlignment: MainAxisAlignment.spaceBetween,
children: [
const Text('Клиенты', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
if (!_isClientMode)
InkWell(
onTap: _showAddClientDialog,
borderRadius: BorderRadius.circular(10),
child: Container(
padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
decoration: BoxDecoration(gradient: AppConfig.brandGradient, borderRadius: BorderRadius.circular(10)),
child: const Text('+ Добавить клиента',
style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
),
),
],
),
const SizedBox(height: 12),
if (_clients.isEmpty)
Container(
padding: const EdgeInsets.all(24),
decoration: BoxDecoration(color: AppConfig.cardDark, borderRadius: BorderRadius.circular(14)),
alignment: Alignment.center,
child: const Text('Клиентов пока нет — нажмите «+ Добавить клиента»',
style: TextStyle(color: AppConfig.textSecondary)),
)
else
..._clients.map((c) => Container(
margin: const EdgeInsets.only(bottom: 8),
padding: const EdgeInsets.all(12),
decoration: BoxDecoration(
color: AppConfig.cardDark,
borderRadius: BorderRadius.circular(12),
border: Border.all(color: AppConfig.borderDark),
),
child: Column(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
Text('${c['name']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
if ((c['phone'] ?? '').toString().isNotEmpty)
Text('Тел: ${c['phone']}', style: const TextStyle(color: AppConfig.textSecondary, fontSize: 12)),
if ((c['address'] ?? '').toString().isNotEmpty)
Text('Адрес: ${c['address']}', style: const TextStyle(color: AppConfig.textSecondary, fontSize: 12)),
],
),
)),
],
);
}
void showAddClientDialog() {
final nameCtrl = TextEditingController();
final phoneCtrl = TextEditingController();
final addrCtrl = TextEditingController();
showDialog(
context: context,
builder: () => AlertDialog(
backgroundColor: AppConfig.cardDark,
title: const Text('Новый клиент', style: TextStyle(color: Colors.white, fontSize: 16)),
content: Column(
mainAxisSize: MainAxisSize.min,
children: [
_smallField('ФИО клиента', nameCtrl),
const SizedBox(height: 8),
_smallField('Телефон / WhatsApp / Telegram', phoneCtrl),
const SizedBox(height: 8),
_smallField('Адрес / ПВЗ выдачи', addrCtrl),
],
),
actions: [
TextButton(onPressed: () => Navigator.pop(context), child: const Text('Отмена')),
ElevatedButton(
style: ElevatedButton.styleFrom(backgroundColor: AppConfig.gradStart),
onPressed: () async {
if (nameCtrl.text.trim().isEmpty) return;
Navigator.pop(context);
await SupabaseService.addClient({
'name': nameCtrl.text.trim(),
'phone': phoneCtrl.text.trim(),
'address': addrCtrl.text.trim(),
});
await _loadAllData();
},
child: const Text('Сохранить', style: TextStyle(color: Colors.white)),
),
],
),
);
}
// ==================== 4. СЧЕТА (АВТОРАСЧЁТ В РУБЛЯХ) ====================
Widget _buildBillsTab() {
if (_purchases.isEmpty || _clients.isEmpty) {
return const Center(
child: Padding(
padding: EdgeInsets.all(20),
child: Text(
'Для авторасчёта счёта создайте хотя бы одного клиента, одну закупку и добавьте товар',
textAlign: TextAlign.center,
style: TextStyle(color: AppConfig.textSecondary),
),
),
);
}
final purchase = _purchases.firstWhere(
(p) => p['id'].toString() == _billPurchaseId,
orElse: () => _purchases.first,
);
final client = _clients.firstWhere(
(c) => c['id'].toString() == _billClientId,
orElse: () => _clients.first,
);
final allPurchaseItems = _orders.where((o) => o['purchase_id'] == purchase['id']).toList();
final clientItems = allPurchaseItems.where((o) => o['client_id'] == client['id']).toList();
final totalPurchaseWeight =
allPurchaseItems.fold(0, (sum, e) => sum + ((e['weight_kg'] ?? 0) as num).toDouble());
final clientWeight = clientItems.fold(0, (sum, e) => sum + ((e['weight_kg'] ?? 0) as num).toDouble());
final shareRatio = totalPurchaseWeight > 0 ? (clientWeight / totalPurchaseWeight) : 0.0;
final buyoutRub = clientItems.fold(0, (sum, e) => sum + ((e['price_rub_fixed'] ?? 0) as num).toDouble());
final unpaidBuyoutRub = clientItems
.where((e) => e['is_paid_by_client'] != true)
.fold(0, (sum, e) => sum + ((e['price_rub_fixed'] ?? 0) as num).toDouble());
final chinaKzKzt = clientWeight * _chinaKzRateKzt;
final chinaKzRub = chinaKzKzt * _kztRate;
final city = purchase['kz_city']?.toString() ?? 'Костанай';
final vol = ((purchase['box_volume_m3'] ?? 0.06) as num).toDouble();
final decl = (purchase['declared_value_rub'] ?? 3000) as int;
final extra = ((purchase['extra_services_rub'] ?? 0) as num).toDouble();
final luchBase = AppConfig.getLuchBasePrice(city, totalPurchaseWeight, vol);
final ins = AppConfig.calcLuchInsurance(decl);
const smsFee = 20;
final totalSpLuchRub = luchBase + ins + smsFee + extra;
final clientLuchRub = totalSpLuchRub * shareRatio;
final packRub = double.tryParse(_packRubCtrl.text.replaceAll(',', '.')) ?? 0.0;
final grandTotalRub = unpaidBuyoutRub + chinaKzRub + clientLuchRub + packRub;
final billText = 'Счёт по закупке ${purchase['title']} (${client['name']}):\n'
'• Товаров: ${clientItems.length} шт., вес: ${clientWeight.toStringAsFixed(2)} кг\n'
'• Выкуп товаров в Китае: ${AppConfig.formatMoney(buyoutRub)} ₽ (${unpaidBuyoutRub > 0 ? "к оплате ${AppConfig.formatMoney(unpaidBuyoutRub)} ₽" : "Оплачен"})\n'
'• Доставка Китай → $city: ${chinaKzKzt.toStringAsFixed(0)} ₸ (${AppConfig.formatMoney(chinaKzRub)} ₽)\n'
'• Доля доставки $city → Стерлитамак (${(shareRatio * 100).toStringAsFixed(1)}%): ${AppConfig.formatMoney(clientLuchRub)} ₽\n'
'• Индивидуальная упаковка: ${AppConfig.formatMoney(packRub)} ₽\n'
'ИТОГО К ОПЛАТЕ: ${AppConfig.formatMoney(grandTotalRub)} ₽';
return ListView(
padding: const EdgeInsets.all(14),
children: [
const Text('Счёт клиенту (авторасчёт)',
style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
const SizedBox(height: 10),
Row(
children: [
Expanded(
child: DropdownButtonFormField(
value: purchase['id'].toString(),
dropdownColor: AppConfig.cardDark,
style: const TextStyle(color: Colors.white, fontSize: 13),
decoration: InputDecoration(labelText: 'Закупка', filled: true, fillColor: AppConfig.cardDark),
items: _purchases
.map((p) => DropdownMenuItem(value: p['id'].toString(), child: Text(p['title'].toString())))
.toList(),
onChanged: (v) => setState(() => _billPurchaseId = v),
),
),
const SizedBox(width: 8),
Expanded(
child: DropdownButtonFormField(
value: client['id'].toString(),
dropdownColor: AppConfig.cardDark,
style: const TextStyle(color: Colors.white, fontSize: 13),
decoration: InputDecoration(labelText: 'Клиент', filled: true, fillColor: AppConfig.cardDark),
items: _clients
.map((c) => DropdownMenuItem(value: c['id'].toString(), child: Text(c['name'].toString())))
.toList(),
onChanged: (v) => setState(() => _billClientId = v),
),
),
],
),
const SizedBox(height: 12),
Container(
padding: const EdgeInsets.all(14),
decoration: BoxDecoration(
color: AppConfig.cardDark,
borderRadius: BorderRadius.circular(14),
border: Border.all(color: AppConfig.borderDark),
),
child: Column(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
Text('Позиции клиента: ${clientItems.length} шт. · Вес: ${clientWeight.toStringAsFixed(2)} кг',
style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
Text('Доля в общей коробке ${purchase['title']}: ${(shareRatio * 100).toStringAsFixed(1)}%',
style: const TextStyle(color: AppConfig.textSecondary, fontSize: 12)),
const Divider(color: AppConfig.borderDark, height: 18),
_billRow(
'Выкуп товаров (${unpaidBuyoutRub > 0 ? "Не оплачен" : "Оплачен"})',
'${AppConfig.formatMoney(buyoutRub)} ₽',
),
_billRow(
'Китай → $city (${chinaKzKzt.toStringAsFixed(0)} ₸)',
'${AppConfig.formatMoney(chinaKzRub)} ₽',
),
_billRow(
'Доля $city → Стерлитамак (из $totalSpLuchRub ₽)',
'${AppConfig.formatMoney(clientLuchRub)} ₽',
),
const SizedBox(height: 8),
TextField(
controller: packRubCtrl,
keyboardType: const TextInputType.numberWithOptions(decimal: true),
style: const TextStyle(color: Colors.white, fontSize: 13),
onChanged: () => setState(() {}),
decoration: InputDecoration(
labelText: 'Личная упаковка клиента в Стерлитамаке (₽)',
filled: true,
fillColor: AppConfig.fieldDark,
),
),
const Divider(color: AppConfig.borderDark, height: 20),
Row(
mainAxisAlignment: MainAxisAlignment.spaceBetween,
children: [
const Text('ИТОГО К ОПЛАТЕ:',
style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
Text('${AppConfig.formatMoney(grandTotalRub)} ₽',
style: const TextStyle(color: AppConfig.gradStart, fontWeight: FontWeight.bold, fontSize: 19)),
],
),
const SizedBox(height: 12),
InkWell(
onTap: () {
Clipboard.setData(ClipboardData(text: billText));
ScaffoldMessenger.of(context).showSnackBar(
const SnackBar(content: Text('Счёт скопирован для отправки клиенту')),
);
},
borderRadius: BorderRadius.circular(12),
child: Container(
padding: const EdgeInsets.symmetric(vertical: 13),
decoration: BoxDecoration(gradient: AppConfig.brandGradient, borderRadius: BorderRadius.circular(12)),
alignment: Alignment.center,
child: const Text('Скопировать счёт для клиента',
style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
),
),
],
),
),
],
);
}
Widget _billRow(String left, String right) {
return Padding(
padding: const EdgeInsets.symmetric(vertical: 4),
child: Row(
mainAxisAlignment: MainAxisAlignment.spaceBetween,
children: [
Flexible(child: Text(left, style: const TextStyle(color: AppConfig.textSecondary, fontSize: 12))),
Text(right, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13)),
],
),
);
}
// ==================== 5. ЕЩЁ И НАСТРОЙКИ ====================
Widget _buildMoreTab() {
return ListView(
padding: const EdgeInsets.all(14),
children: [
const Text('Настройки и справочники',
style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
const SizedBox(height: 12),
ListTile(
tileColor: AppConfig.cardDark,
shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
leading: const Icon(Icons.account_balance, color: AppConfig.gradStart),
title: const Text('Открыть встроенный браузер РСХБ', style: TextStyle(color: Colors.white)),
subtitle: Text(_rshbUrl, style: const TextStyle(color: AppConfig.textSecondary, fontSize: 11)),
onTap: _openRshbBrowser,
),
const SizedBox(height: 8),
ListTile(
tileColor: AppConfig.cardDark,
shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
leading: const Icon(Icons.open_in_browser, color: AppConfig.gradStart),
title: const Text('Открыть РСХБ во внешнем браузере', style: TextStyle(color: Colors.white)),
onTap: () => launchUrl(Uri.parse(_rshbUrl), mode: LaunchMode.externalApplication),
),
],
);
}
}
