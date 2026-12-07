import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../app_config.dart';

class ClientCalcModal extends StatefulWidget {
  final double cnyRate;
  final double kztRate;
  final double chinaKzRateKzt;
  final double defaultCommPct;
  final double minCommRub;
  final Function(double totalRub) onCalculated;

  const ClientCalcModal({
    super.key,
    required this.cnyRate,
    required this.kztRate,
    required this.chinaKzRateKzt,
    required this.defaultCommPct,
    required this.minCommRub,
    required this.onCalculated,
  });

  @override
  State<ClientCalcModal> createState() => _ClientCalcModalState();
}

class _ClientCalcModalState extends State<ClientCalcModal> {
  final _priceCnyCtrl = TextEditingController(text: '14.82');
  final _weightGramsCtrl = TextEditingController(text: '350');
  late final TextEditingController _commPctCtrl;
  late final TextEditingController _minCommCtrl;
  String _selectedCity = 'Костанай';

  @override
  void initState() {
    super.initState();
    _commPctCtrl = TextEditingController(text: widget.defaultCommPct.toStringAsFixed(0));
    _minCommCtrl = TextEditingController(text: widget.minCommRub.toStringAsFixed(0));
  }

  @override
  void dispose() {
    _priceCnyCtrl.dispose();
    _weightGramsCtrl.dispose();
    _commPctCtrl.dispose();
    _minCommCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final priceCny = double.tryParse(_priceCnyCtrl.text.replaceAll(',', '.')) ?? 0.0;
    final weightGrams = double.tryParse(_weightGramsCtrl.text.replaceAll(',', '.')) ?? 0.0;
    final commPct = double.tryParse(_commPctCtrl.text.replaceAll(',', '.')) ?? 0.0;
    final minComm = double.tryParse(_minCommCtrl.text.replaceAll(',', '.')) ?? 0.0;

    final weightKg = weightGrams / 1000.0;
    final buyoutRub = priceCny * widget.cnyRate;
    final chinaKzKzt = weightKg * widget.chinaKzRateKzt;
    final chinaKzRub = chinaKzKzt * widget.kztRate;

    // Доля в сборной посылке ТК Луч (30 кг коробка)
    final boxPrice = AppConfig.getLuchBasePrice(_selectedCity, 15.0, 0.06);
    final luchShareRub = (boxPrice / 30.0) * weightKg;

    final rawComm = buyoutRub * (commPct / 100.0);
    final commRub = buyoutRub > 0 ? (rawComm < minComm ? minComm : rawComm) : 0.0;

    final totalRub = buyoutRub + chinaKzRub + luchShareRub + commRub;

    final shareText = 'Расчёт стоимости товара:\n'
        '• Выкуп (${AppConfig.formatMoney(priceCny)} ¥ × ${widget.cnyRate}): ${AppConfig.formatMoney(buyoutRub)} ₽\n'
        '• Доставка Китай → $_selectedCity (${weightGrams.toStringAsFixed(0)} г): ${chinaKzKzt.toStringAsFixed(0)} ₸ (${AppConfig.formatMoney(chinaKzRub)} ₽)\n'
        '• Доставка $_selectedCity → Стерлитамак (ТК Луч): ${AppConfig.formatMoney(luchShareRub)} ₽\n'
        '• Комиссия организатора: ${AppConfig.formatMoney(commRub)} ₽\n'
        'Итого к оплате: ${AppConfig.formatMoney(totalRub)} ₽';

    return Dialog(
      insetPadding: EdgeInsets.zero,
      backgroundColor: Colors.transparent,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppConfig.cardDark,
          border: Border.all(color: AppConfig.borderDark),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Быстрый расчёт для клиента',
                    style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () {
                      widget.onCalculated(totalRub);
                      Navigator.of(context).pop();
                    },
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: _numInput('Цена товара (¥)', _priceCnyCtrl)),
                  const SizedBox(width: 10),
                  Expanded(child: _numInput('Примерный вес (г)', _weightGramsCtrl)),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: _numInput('Комиссия (%)', _commPctCtrl)),
                  const SizedBox(width: 10),
                  Expanded(child: _numInput('Мин. комиссия (₽)', _minCommCtrl)),
                ],
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: _selectedCity,
                dropdownColor: AppConfig.cardDark,
                style: const TextStyle(color: Colors.white, fontSize: 14),
                decoration: InputDecoration(
                  labelText: 'Склад в Казахстане → Стерлитамак',
                  labelStyle: const TextStyle(color: AppConfig.textSecondary, fontSize: 12),
                  filled: true,
                  fillColor: AppConfig.fieldDark,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
                items: AppConfig.luchTariffs.keys
                    .map((city) => DropdownMenuItem(value: city, child: Text(city)))
                    .toList(),
                onChanged: (v) => setState(() => _selectedCity = v ?? 'Костанай'),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppConfig.fieldDark,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppConfig.borderDark),
                ),
                child: Column(
                  children: [
                    _rowLine('Выкуп (${AppConfig.formatMoney(priceCny)} ¥)', '${AppConfig.formatMoney(buyoutRub)} ₽'),
                    _rowLine('Китай → $_selectedCity (${widget.chinaKzRateKzt.toStringAsFixed(0)} ₸/кг)',
                        '${chinaKzKzt.toStringAsFixed(0)} ₸ / ${AppConfig.formatMoney(chinaKzRub)} ₽'),
                    _rowLine('$_selectedCity → Стерлитамак (ТК Луч)', '${AppConfig.formatMoney(luchShareRub)} ₽'),
                    _rowLine('Комиссия организатора', '${AppConfig.formatMoney(commRub)} ₽'),
                    const Divider(color: AppConfig.borderDark, height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Итого клиенту:',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                        Text('${AppConfig.formatMoney(totalRub)} ₽',
                            style: const TextStyle(color: AppConfig.gradStart, fontWeight: FontWeight.bold, fontSize: 18)),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              InkWell(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: shareText));
                  widget.onCalculated(totalRub);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Расчёт скопирован в буфер обмена')),
                  );
                },
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  decoration: BoxDecoration(
                    gradient: AppConfig.brandGradient,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: const Text(
                    'Скопировать расчёт для клиента',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _numInput(String label, TextEditingController ctrl) {
    return TextField(
      controller: ctrl,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: AppConfig.textSecondary, fontSize: 12),
        filled: true,
        fillColor: AppConfig.fieldDark,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  Widget _rowLine(String left, String right) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(left, style: const TextStyle(color: AppConfig.textSecondary, fontSize: 12)),
          Text(right, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
