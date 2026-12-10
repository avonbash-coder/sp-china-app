import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import '../app_config.dart';

class AiParserService {
    static const String _zaiEndpoint =
      'https://api.z.' + 'ai/api/paas/v4/chat/completions';
  static const String _proxyEndpoint =
      'https://openai.api.' + 'proxyapi.ru/v1/chat/completions';

  /// Возвращает (jsonString, engineInfo)
  static Future<(String, String)> _requestVisionJson(
      String base64Img, String prompt) async {
    String zaiFailReason = 'ключ ZAI_API_KEY пустой';

    // 1. Попытка через бесплатный Z.ai (glm-4.6v-flash)
    if (AppConfig.zaiApiKey.isNotEmpty) {
      try {
        final response = await http
            .post(
              Uri.parse(_zaiEndpoint),
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer ${AppConfig.zaiApiKey}',
              },
              body: jsonEncode({
                'model': 'glm-4.6v-flash',
                'temperature': 0.1,
                'messages': [
                  {
                    'role': 'user',
                    'content': [
                      {
                        'type': 'image_url',
                        'image_url': {'url': 'data:image/jpeg;base64,$base64Img'}
                      },
                      {'type': 'text', 'text': prompt},
                    ]
                  }
                ]
              }),
            )
            .timeout(const Duration(seconds: 30));

        if (response.statusCode == 200) {
          final decoded = jsonDecode(utf8.decode(response.bodyBytes));
          String content =
              decoded['choices'][0]['message']['content'] ?? '{}';
          final clean =
              content.replaceAll('```json', '').replaceAll('```', '').trim();
          return (clean, 'Z.ai бесплатно');
        } else {
          zaiFailReason = 'Z.ai код ${response.statusCode}: ${response.body}';
        }
      } catch (e) {
        zaiFailReason = 'сбой Z.ai: $e';
      }
    }

    // 2. Резерв через платный ProxyAPI (gpt-4o-mini)
    if (AppConfig.proxyApiKey.isEmpty) {
      throw Exception('Ошибка распознавания ($zaiFailReason), резервный ключ пуст');
    }

    final response = await http.post(
      Uri.parse(_proxyEndpoint),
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
      throw Exception(
          'Ошибка ($zaiFailReason | ProxyAPI ${response.statusCode}: ${response.body})');
    }

    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    String content = decoded['choices'][0]['message']['content'] ?? '{}';
    final clean = content.replaceAll('```json', '').replaceAll('```', '').trim();
    return (clean, 'ProxyAPI платно — $zaiFailReason');
  }

  /// Распознавание скриншота заказа (Pinduoduo / Taobao / 1688 / Poizon)
  static Future<Map<String, dynamic>> parseOrderScreenshot(
      Uint8List imageBytes) async {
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

    final (content, engineInfo) = await _requestVisionJson(base64Img, prompt);
    final Map<String, dynamic> data = jsonDecode(content);
    data['_engine'] = engineInfo;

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

  /// Распознавание банковского чека оплаты (РСХБ / СБП / Alipay)
  static Future<Map<String, dynamic>> parseReceiptScreenshot(
      Uint8List imageBytes) async {
    final base64Img = base64Encode(imageBytes);

    const prompt = '''
Извлеки данные банковского чека (РСХБ / СБП / Alipay) в строгий JSON без markdown:
{
  "amount_rub": 0.0,
  "amount_cny": 0.0,
  "card_mask": "Последние 4 цифры карты (например из 626304******1810 взять 1810)",
  "operation_id": "Идентификатор операции / номер документа",
  "receipt_time": "DD.MM.YYYY HH:MM:SS"
}
Правила:
1. В чеках РСХБ вверху может быть сумма в юанях (- 18,79 ¥), а внизу строка "Сумма операции в валюте счёта" (например 247.54) — в amount_rub записывай ИМЕННО сумму в рублях (в валюте счёта), а в amount_cny сумму в юанях.
2. Если поле не найдено — оставь "" или 0.
''';

    final (content, engineInfo) = await _requestVisionJson(base64Img, prompt);
    final Map<String, dynamic> data = jsonDecode(content);
    data['_engine'] = engineInfo;
    return data;
  }
}
