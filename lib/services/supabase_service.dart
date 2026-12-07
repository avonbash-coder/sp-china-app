import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseService {
  static final SupabaseClient client = Supabase.instance.client;

  // --- НАСТРОЙКИ И КУРСЫ ---
  static Future<Map<String, dynamic>> getSettings() async {
    final res = await client.from('app_settings').select().eq('id', 1).maybeSingle();
    return res ??
        {
          'rshb_url': 'https://rshb.ru',
          'china_kz_rate_kzt': 1850,
          'default_commission_pct': 15,
          'min_commission_rub': 50,
        };
  }

  static Future<void> updateSettings(Map<String, dynamic> patch) async {
    patch['updated_at'] = DateTime.now().toIso8601String();
    await client.from('app_settings').update(patch).eq('id', 1);
  }

  static Future<List<Map<String, dynamic>>> getRatesArchive() async {
    final res = await client
        .from('rates_archive')
        .select()
        .order('rate_date', ascending: false)
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(res);
  }

  static Future<void> saveRateSnapshot({
    required double cny,
    required double usd,
    required double kzt,
    String? dateIso,
  }) async {
    final today = dateIso ?? DateTime.now().toIso8601String().split('T').first;
    await client.from('rates_archive').insert({
      'rate_date': today,
      'cny_rub': cny,
      'usd_rub': usd,
      'kzt_rub': kzt,
    });
  }

  // --- КЛИЕНТЫ ---
  static Future<List<Map<String, dynamic>>> getClients() async {
    final res = await client.from('clients').select().order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(res);
  }

  static Future<Map<String, dynamic>> addClient(Map<String, dynamic> data) async {
    final res = await client.from('clients').insert(data).select().single();
    return res;
  }

  // --- ЗАКУПКИ ---
  static Future<List<Map<String, dynamic>>> getPurchases() async {
    final res = await client.from('purchases').select().order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(res);
  }

  static Future<Map<String, dynamic>> addPurchase(Map<String, dynamic> data) async {
    final res = await client.from('purchases').insert(data).select().single();
    return res;
  }

  static Future<void> updatePurchase(String id, Map<String, dynamic> patch) async {
    await client.from('purchases').update(patch).eq('id', id);
  }

  // --- ТОВАРЫ / ЗАКАЗЫ ---
  static Future<List<Map<String, dynamic>>> getOrderItems() async {
    final res = await client.from('order_items').select().order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(res);
  }

  static Future<bool> isDuplicateOrderNo(String orderNo) async {
    if (orderNo.trim().isEmpty) return false;
    final res = await client
        .from('order_items')
        .select('id')
        .eq('platform_order_no', orderNo.trim())
        .maybeSingle();
    return res != null;
  }

  static Future<Map<String, dynamic>> addOrderItem(Map<String, dynamic> data) async {
    final res = await client.from('order_items').insert(data).select().single();
    return res;
  }

  static Future<void> updateOrderItem(String id, Map<String, dynamic> patch) async {
    await client.from('order_items').update(patch).eq('id', id);
  }

  // --- ЗАГРУЗКА ФОТО В ОБЛАКО ---
  static Future<String?> uploadMedia(Uint8List bytes, String ext) async {
    try {
      final fileName = '${DateTime.now().millisecondsSinceEpoch}.$ext';
      await client.storage.from('sp-media').uploadBinary(fileName, bytes);
      return client.storage.from('sp-media').getPublicUrl(fileName);
    } catch (_) {
      return null;
    }
  }
}
