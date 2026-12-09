import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../app_config.dart';
import '../services/ai_parser_service.dart';
import '../services/supabase_service.dart';

class OrderFormModal extends StatefulWidget {
  final List<Map<String, dynamic>> purchases;
  final List<Map<String, dynamic>> clients;
  final double cnyRate;
  final Map<String, dynamic>? existingItem;
  final VoidCallback onSaved;

  const OrderFormModal({
    super.key,
    required this.purchases,
    required this.clients,
    required this.cnyRate,
    this.existingItem,
    required this.onSaved,
  });

  @override
  State<OrderFormModal> createState() => _OrderFormModalState();
}

class _OrderFormModalState extends State<OrderFormModal> {
  final _titleRuCtrl = TextEditingController();
  final _titleOrigCtrl = TextEditingController();
  final _skuCtrl = TextEditingController();
  final _priceCnyCtrl = TextEditingController(text: '0');
  final _qtyCtrl = TextEditingController(text: '1');
  final _paidCnyCtrl = TextEditingController(text: '0');
  final _shopCtrl = TextEditingController();
  final _orderNoCtrl = TextEditingController();
  final _trackCtrl = TextEditingController();
  final _urlCtrl = TextEditingController();
  final _weightKgCtrl = TextEditingController(text: '0');

  String? _selectedPurchaseId;
  String? _selectedClientId;
  String _platform = 'Pinduoduo';
  String _orderTimeLocal = '';
  String _cardMask = '';
  String? _photoUrl;
  bool _isPaidByClient = true;
  bool _weightLocked = false;
  bool _showOrig = false;
  bool _isParsing = false;
  bool _isSaving = false;
  String? _aiStatusMsg;

  @override
  void initState() {
    super.initState();
    if (widget.purchases.isNotEmpty) {
      _selectedPurchaseId = widget.purchases.first['id']?.toString();
    }
    if (widget.clients.isNotEmpty) {
      _selectedClientId = widget.clients.first['id']?.toString();
    }

    final item = widget.existingItem;
    if (item != null) {
      _selectedPurchaseId = item['purchase_id']?.toString() ?? _selectedPurchaseId;
      _selectedClientId = item['client_id']?.toString() ?? _selectedClientId;
      _platform = item['platform']?.toString() ?? 'Pinduoduo';
      _titleRuCtrl.text = item['title_ru']?.toString() ?? '';
      _titleOrigCtrl.text = item['title_orig']?.toString() ?? '';
      _skuCtrl.text = item['sku_variant']?.toString() ?? '';
      _priceCnyCtrl.text = (item['price_cny'] ?? 0).toString();
      _qtyCtrl.text = (item['qty'] ?? 1).toString();
      _paidCnyCtrl.text = (item['paid_cny'] ?? 0).toString();
      _shopCtrl.text = item['shop_name']?.toString() ?? '';
      _orderNoCtrl.text = item['platform_order_no']?.toString() ?? '';
      _trackCtrl.text = item['china_track']?.toString() ?? '';
      _urlCtrl.text = item['product_url']?.toString() ?? '';
      _weightKgCtrl.text = (item['weight_kg'] ?? 0).toString();
      _photoUrl = item['photo_url']?.toString();
      _isPaidByClient = item['is_paid_by_client'] ?? true;
      _weightLocked = item['weight_locked'] ?? false;
      _cardMask = item['receipt_mask']?.toString() ?? '';
    }
  }

  @override
  void dispose() {
    _titleRuCtrl.dispose();
    _titleOrigCtrl.dispose();
    _skuCtrl.dispose();
    _priceCnyCtrl.dispose();
    _qtyCtrl.dispose();
    _paidCnyCtrl.dispose();
    _shopCtrl.dispose();
    _orderNoCtrl.dispose();
    _trackCtrl.dispose();
    _urlCtrl.dispose();
    _weightKgCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAndParseScreenshot() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (picked == null) return;

    setState(() {
      _isParsing = true;
      _aiStatusMsg = 'ИИ распознаёт скриншот и переводит поля...';
    });

    try {
      final Uint8List bytes = await picked.readAsBytes();
      final uploadedUrl = await SupabaseService.uploadMedia(bytes, 'jpg');
      final parsed = await AiParserService.parseOrderScreenshot(bytes);

      final orderNo = (parsed['platform_order_no'] ?? '').toString();
      final isDup = await SupabaseService.isDuplicateOrderNo(orderNo);

      if (!mounted) return;
      setState(() {
        if (uploadedUrl != null) _photoUrl = uploadedUrl;
        _platform = (parsed['platform'] ?? 'Pinduoduo').toString();
        _titleRuCtrl.text = (parsed['title_ru'] ?? '').toString();
        _titleOrigCtrl.text = (parsed['title_orig'] ?? '').toString();
        _skuCtrl.text = (parsed['sku_variant'] ?? '').toString();
        _priceCnyCtrl.text = (parsed['price_cny'] ?? 0).toString();
        _qtyCtrl.text = (parsed['qty'] ?? 1).toString();
        _paidCnyCtrl.text = (parsed['paid_cny'] ?? parsed['price_cny'] ?? 0).toString();
        _shopCtrl.text = (parsed['shop_name'] ?? '').toString();
        _orderNoCtrl.text = orderNo;
        _trackCtrl.text = (parsed['china_track'] ?? '').toString();
        _orderTimeLocal = (parsed['order_time_local'] ?? '').toString();
        _cardMask = (parsed['card_mask'] ?? '').toString();
        _        final engine = (parsed['_engine'] ?? '').toString();
        _aiStatusMsg = isDup
            ? '⚠️ Внимание: заказ № $orderNo уже есть в базе! ($engine)'
            : '✅ Распознано ($engine) · Дублей не найдено';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _aiStatusMsg = '❌ Ошибка распознавания: $e';
      });
    } finally {
      if (mounted) setState(() => _isParsing = false);
    }
  }
  Future<void> _pickAndParseReceipt() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (picked == null) return;

    setState(() {
      _isParsing = true;
      _aiStatusMsg = 'ИИ распознаёт банковский чек (РСХБ / СБП / Alipay)...';
    });

    try {
      final Uint8List bytes = await picked.readAsBytes();
      final parsed = await AiParserService.parseReceiptScreenshot(bytes);

      final amountRub = (parsed['amount_rub'] ?? 0).toString();
      final mask = (parsed['card_mask'] ?? '').toString();
      final opId = (parsed['operation_id'] ?? '').toString();
      final time = (parsed['receipt_time'] ?? '').toString();

      if (!mounted) return;
      setState(() {
        if (mask.isNotEmpty) _cardMask = mask;
        _aiStatusMsg =
            '✅ Чек распознан (${parsed['_engine'] ?? ''}): $amountRub ₽${mask.isNotEmpty ? " · карта *$mask" : ""}${time.isNotEmpty ? " · $time" : ""}${opId.isNotEmpty ? " (№$opId)" : ""}';
 });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _aiStatusMsg = '❌ Ошибка распознавания чека: $e';
      });
    } finally {
      if (mounted) setState(() => _isParsing = false);
    }
  }

  Future<void> _saveOrder() async {
    if (_titleRuCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Введите наименование товара')),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final priceCny = double.tryParse(_priceCnyCtrl.text.replaceAll(',', '.')) ?? 0.0;
      final qty = int.tryParse(_qtyCtrl.text) ?? 1;
      final paidCny = double.tryParse(_paidCnyCtrl.text.replaceAll(',', '.')) ?? (priceCny * qty);
      final weightKg = double.tryParse(_weightKgCtrl.text.replaceAll(',', '.')) ?? 0.0;
      final rate = widget.existingItem != null
          ? ((widget.existingItem!['currency_rate'] ?? widget.cnyRate) as num).toDouble()
          : widget.cnyRate;
      final priceRubFixed = paidCny * rate;

      final payload = {
        'purchase_id': _selectedPurchaseId,
        'client_id': _selectedClientId,
        'platform': _platform,
        'platform_order_no': _orderNoCtrl.text.trim(),
        'shop_name': _shopCtrl.text.trim(),
        'title_ru': _titleRuCtrl.text.trim(),
        'title_orig': _titleOrigCtrl.text.trim(),
        'sku_variant': _skuCtrl.text.trim(),
        'photo_url': _photoUrl,
        'product_url': _urlCtrl.text.trim(),
        'price_cny': priceCny,
        'qty': qty,
        'paid_cny': paidCny,
        'currency_rate': rate,
        'price_rub_fixed': priceRubFixed,
        'is_paid_by_client': _isPaidByClient,
        'china_track': _trackCtrl.text.trim(),
        'receipt_mask': _cardMask,
        'weight_kg': weightKg,
        'weight_locked': _weightLocked,
      };

      if (widget.existingItem == null) {
        await SupabaseService.addOrderItem(payload);
      } else {
        await SupabaseService.updateOrderItem(widget.existingItem!['id'].toString(), payload);
      }

      widget.onSaved();
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Ошибка сохранения: $e')));
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final paidCny = double.tryParse(_paidCnyCtrl.text.replaceAll(',', '.')) ?? 0.0;
    final rate = widget.existingItem != null
        ? ((widget.existingItem!['currency_rate'] ?? widget.cnyRate) as num).toDouble()
        : widget.cnyRate;
    final rubTotal = paidCny * rate;

    return Dialog(
      insetPadding: EdgeInsets.zero,
      backgroundColor: Colors.transparent,
      child: Container(
        width: double.infinity,
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.92),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppConfig.cardDark,
          border: Border.all(color: AppConfig.borderDark),
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    widget.existingItem == null ? 'Новый заказ · $_platform' : 'Редактирование карточки',
                    style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 8), 
                            InkWell(
                onTap: _isParsing ? null : _pickAndParseScreenshot,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppConfig.fieldDark,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppConfig.gradStart),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (_isParsing)
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: AppConfig.gradStart),
                        )
                      else
                        const Icon(Icons.document_scanner_outlined, color: AppConfig.gradStart),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          _isParsing
                              ? 'ИИ распознаёт скриншот...'
                              : '1. Скриншот заказа Pinduoduo / 1688 (ИИ)',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              InkWell(
                onTap: _isParsing ? null : _pickAndParseReceipt,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  decoration: BoxDecoration(
                    color: AppConfig.fieldDark,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppConfig.borderDark),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.receipt_long_outlined, color: AppConfig.successGreen, size: 20),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          _cardMask.isNotEmpty
                              ? '2. Чек оплаты (карта *$_cardMask) · Загрузить другой'
                              : '2. Загрузить скриншот чека (РСХБ / СБП / Alipay)',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
if (_aiStatusMsg != null) ...[
const SizedBox(height: 8),
Text(
_aiStatusMsg!,
style: TextStyle(
color: _aiStatusMsg!.startsWith('✅') ? AppConfig.successGreen : AppConfig.warningAmber,
fontSize: 12,
),
),
],
const SizedBox(height: 12),
Row(
children: [
Expanded(
child: DropdownButtonFormField(
value: widget.purchases.any((p) => p['id'].toString() == _selectedPurchaseId)
? _selectedPurchaseId
: null,
dropdownColor: AppConfig.cardDark,
style: const TextStyle(color: Colors.white, fontSize: 13),
decoration: _inputDeco('Закупка'),
items: widget.purchases
.map((p) => DropdownMenuItem(
value: p['id'].toString(),
child: Text(p['title'].toString(), overflow: TextOverflow.ellipsis),
))
.toList(),
onChanged: (v) => setState(() => _selectedPurchaseId = v),
),
),
const SizedBox(width: 8),
Expanded(
child: DropdownButtonFormField(
value: widget.clients.any((c) => c['id'].toString() == _selectedClientId)
? _selectedClientId
: null,
dropdownColor: AppConfig.cardDark,
style: const TextStyle(color: Colors.white, fontSize: 13),
decoration: _inputDeco('Клиент'),
items: widget.clients
.map((c) => DropdownMenuItem(
value: c['id'].toString(),
child: Text(c['name'].toString(), overflow: TextOverflow.ellipsis),
))
.toList(),
onChanged: (v) => setState(() => _selectedClientId = v),
),
),
],
),
const SizedBox(height: 10),
TextField(
controller: _titleRuCtrl,
style: const TextStyle(color: Colors.white, fontSize: 14),
decoration: _inputDeco('Наименование (RU)'),
),
if (_titleOrigCtrl.text.isNotEmpty) ...[
Align(
alignment: Alignment.centerLeft,
child: TextButton(
onPressed: () => setState(() => _showOrig = !_showOrig),
child: Text(
_showOrig ? 'Скрыть оригинал (CN/EN)' : 'Показать оригинал (CN/EN)',
style: const TextStyle(color: AppConfig.gradStart, fontSize: 12),
),
),
),
if (_showOrig)
TextField(
controller: _titleOrigCtrl,
style: const TextStyle(color: AppConfig.textSecondary, fontSize: 12),
decoration: _inputDeco('Оригинал со скриншота'),
),
],
const SizedBox(height: 10),
TextField(
controller: _skuCtrl,
style: const TextStyle(color: Colors.white, fontSize: 13),
decoration: _inputDeco('Вариант / SKU (размер, цвет)'),
),
const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _priceCnyCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      style: const TextStyle(color: Colors.white, fontSize: 14),
                      onChanged: (val) => setState(() {}),
                      decoration: _inputDeco('Цена/шт (¥)'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 80,
                    child: TextField(
                      controller: _qtyCtrl,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(color: Colors.white, fontSize: 14),
                      onChanged: (val) => setState(() {}),
                      decoration: _inputDeco('Кол-во'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _paidCnyCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
                      onChanged: (val) => setState(() {}),
                      decoration: _inputDeco('Paid (¥)'),
                    ),
                  ),
                ],
              ),
const SizedBox(height: 8),
Container(
padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
decoration: BoxDecoration(
color: AppConfig.fieldDark,
borderRadius: BorderRadius.circular(10),
),
child: Row(
mainAxisAlignment: MainAxisAlignment.spaceBetween,
children: [
Text('Выкуп (${AppConfig.formatMoney(paidCny)} ¥ × $rate):',
style: const TextStyle(color: AppConfig.textSecondary, fontSize: 12)),
Text('${AppConfig.formatMoney(rubTotal)} ₽',
style: const TextStyle(color: AppConfig.gradStart, fontWeight: FontWeight.bold, fontSize: 15)),
],
),
),
const SizedBox(height: 10),
Row(
children: [
Expanded(
child: TextField(
controller: _trackCtrl,
keyboardType: TextInputType.visiblePassword,
style: const TextStyle(color: Colors.white, fontSize: 13),
decoration: _inputDeco('Трек-номер по Китаю'),
),
),
const SizedBox(width: 8),
SizedBox(
width: 110,
child: TextField(
controller: _weightKgCtrl,
enabled: !_weightLocked,
keyboardType: const TextInputType.numberWithOptions(decimal: true),
style: const TextStyle(color: Colors.white, fontSize: 13),
decoration: _inputDeco(_weightLocked ? 'Вес 🔒 (кг)' : 'Вес (кг)'),
),
),
],
),
const SizedBox(height: 10),
Row(
children: [
Expanded(
child: TextField(
controller: _orderNoCtrl,
keyboardType: TextInputType.visiblePassword,
style: const TextStyle(color: Colors.white, fontSize: 12),
decoration: _inputDeco('Номер заказа'),
),
),
const SizedBox(width: 8),
Expanded(
child: TextField(
controller: _shopCtrl,
style: const TextStyle(color: Colors.white, fontSize: 12),
decoration: _inputDeco('Магазин'),
),
),
],
),
const SizedBox(height: 10),
TextField(
controller: _urlCtrl,
style: const TextStyle(color: Colors.white, fontSize: 12),
decoration: _inputDeco('Ссылка на товар (для каталога)'),
),
if (_orderTimeLocal.isNotEmpty) ...[
const SizedBox(height: 6),
Text('Время заказа (Стерлитамак UTC+5): $_orderTimeLocal',
style: const TextStyle(color: AppConfig.textSecondary, fontSize: 11)),
],
SwitchListTile(
contentPadding: EdgeInsets.zero,
activeColor: AppConfig.gradStart,
title: const Text('Выкуп оплачен клиентом', style: TextStyle(color: Colors.white, fontSize: 13)),
value: _isPaidByClient,
onChanged: (v) => setState(() => _isPaidByClient = v),
),
const SizedBox(height: 8),
InkWell(
onTap: _isSaving ? null : _saveOrder,
borderRadius: BorderRadius.circular(12),
child: Container(
padding: const EdgeInsets.symmetric(vertical: 14),
decoration: BoxDecoration(
gradient: AppConfig.brandGradient,
borderRadius: BorderRadius.circular(12),
),
alignment: Alignment.center,
child: Text(
_isSaving ? 'Сохранение в облако...' : 'Сохранить карточку товара',
style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
),
),
),
],
),
),
),
);
}
InputDecoration _inputDeco(String label) {
return InputDecoration(
labelText: label,
labelStyle: const TextStyle(color: AppConfig.textSecondary, fontSize: 12),
filled: true,
fillColor: AppConfig.fieldDark,
contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
border: OutlineInputBorder(
borderRadius: BorderRadius.circular(10),
borderSide: const BorderSide(color: AppConfig.borderDark),
),
enabledBorder: OutlineInputBorder(
borderRadius: BorderRadius.circular(10),
borderSide: const BorderSide(color: AppConfig.borderDark),
),
);
}
}
