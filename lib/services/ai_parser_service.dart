import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import '../app_config.dart';

class AiParserService {
    static const String _endpoint =
      'https://openai.api.' + 'proxyapi.ru/v1/chat/completions';


  /// Распознавание скриншота заказа (Pinduoduo / Taobao / 1688 / Poizon)
  static Future<Map<String, dynamic>> parseOrderScreenshot(Uint8List imageBytes) async {
    if (AppConfig.proxyApiKey.isEmpty) {
      throw Exception('Не задан PROXY_API_KEY в GitHub Secrets');
    }

    final base64Img = base64Encode(imageBytes);

    const prompt = '''
Ты — точный парсер скриншотов китайских маркетплейсов (Pinduoduo, Taobao, 1688, Poizon).
Извлеки данные заказа в строгий JSON без markdown-обёртки:
{
  "platform": "Pinduoduo | Taobao | 1688 | Poizon",
  "title_ru": "Компактное название товара на русском (без размера и цвета)",
  "title_orig": "Оригинальное название товара со скриншота (CN или EN)",
  "sku_variant": "Только вариант: размер, цвет, комплектация на русском",
  "price_cny": 0.0,
  "qty": 1,
  "paid_cny": 0.0,
  "shop_name": "Название магазина",
  "platform_order_no": "Номер заказа",
  "order_time_beijing": "YYYY-MM-DD HH:MM:SS",
  "china_track": "Трек-номер по Китаю, если виден, иначе пустая строка",
  "card_mask": "Последние 4 цифры карты оплаты, если видны, иначе пустая строка"
}
Правила:
1. Игнорируй плашки интерфейса ("7-day no-reason returns", рекламу).
2. Если поле не видно или ты не уверен — оставь пустую строку "" или 0 (не придумывай!).
3. paid_cny — итоговая фактически оплаченная сумма со скидкой (Paid / 实付款).
''';

    final response = await http.post(
      Uri.parse(_endpoint),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer ${AppConfig.proxyApiKey}',
      },
      body: jsonEncode({
        'model': 'gpt-4o-mini',
        'temperature': 0.1,
        'messages': [
          {
            'role': 'user',
            'content': [
              {'type': 'text', 'text': prompt},
              {
                'type': 'image_url',
                'image_url': {'url': 'data:image/jpeg;base64,$base64Img'}
              }
            ]
          }
        ]
      }),
    );

    if (response.statusCode != 200) {
      throw Exception('Ошибка ProxyAPI (${response.statusCode}): ${response.body}');
    }

    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    String content = decoded['choices'][0]['message']['content'] ?? '{}';
    content = content.replaceAll('```json', '').replaceAll('```', '').trim();
    final Map<String, dynamic> data = jsonDecode(content);

    // Конвертация времени Пекина (UTC+8) в местное время Стерлитамака (UTC+5)
    final beijingStr = (data['order_time_beijing'] ?? '').toString();
    if (beijingStr.isNotEmpty) {
      try {
        final dtBeijing = DateTime.parse(beijingStr.replaceFirst(' ', 'T'));
        final dtSterlitamak = dtBeijing.subtract(const Duration(hours: 3));
        data['order_time_local'] =
            '${dtSterlitamak.day.toString().padLeft(2, '0')}.${dtSterlitamak.month.toString().padLeft(2, '0')}.${dtSterlitamak.year} '
            '${dtSterlitamak.hour.toString().padLeft(2, '0')}:${dtSterlitamak.minute.toString().padLeft(2, '0')}';
        data['order_date_iso'] =
            '${dtSterlitamak.year}-${dtSterlitamak.month.toString().padLeft(2, '0')}-${dtSterlitamak.day.toString().padLeft(2, '0')}';
      } catch (_) {}
    }

    return data;
  }

  /// Распознавание банковского чека оплаты (РСХБ / Alipay)
  static Future<Map<String, dynamic>> parseReceiptScreenshot(Uint8List imageBytes) async {
    final base64Img = base64Encode(imageBytes);

    const prompt = '''
Извлеки данные банковского чека (РСХБ / СБП / Alipay) в строгий JSON:
{
  "amount_rub": 0.0,
  "card_mask": "4 цифры карты",
  "operation_id": "Номер документа / ID операции",
  "receipt_time": "DD.MM.YYYY HH:MM"
}
Если поле не найдено — оставь "" или 0.
''';

    final response = await http.post(
      Uri.parse(_endpoint),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer ${AppConfig.proxyApiKey}',
      },
      body: jsonEncode({
        'model': 'gpt-4o-mini',
        'temperature': 0.1,
        'messages': [
          {
            'role': 'user',
            'content': [
              {'type': 'text', 'text': prompt},
              {
                'type': 'image_url',
                'image_url': {'url': 'data:image/jpeg;base64,$base64Img'}
              }
            ]
          }
        ]
      }),
    );

    if (response.statusCode != 200) {
      throw Exception('Ошибка распознавания чека: ${response.statusCode}');
    }

    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    String content = decoded['choices'][0]['message']['content'] ?? '{}';
    content = content.replaceAll('```json', '').replaceAll('```', '').trim();
    return jsonDecode(content);
  }
}
