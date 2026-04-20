import 'dart:io';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseService {
  final _supabase = Supabase.instance.client;

  Future<List<dynamic>> getActiveCameras() async {
    // الاتصال الفوري بجدول الكاميرات لجلب المعرفات
    final response = await _supabase.from('cameras').select('*');
    return response;
  }

  Future<void> addTarget({
    required String name,
    required String crimeReason,
    required File imageFile,
  }) async {
    // تشفير اسم ملف الهدف استناداً لقيمة زمنية تمنع التداخل
    final path = 'targets/${DateTime.now().millisecondsSinceEpoch}.jpg';
    
    // إرسال الصورة الجنائية لسحابة التخزين الموزعة
    await _supabase.storage.from('targets').upload(path, imageFile);
    
    // توليد مرجع نصي عام لتتمكن نماذج الذكاء الاصطناعي من قراءة الصورة
    final imageUrl = _supabase.storage.from('targets').getPublicUrl(path);

    // توثيق معلومات الهوية محلياً وترك البايثون يعالج البصمات الوجهية
    await _supabase.from('targets').insert({
      'name': name,
      'crime_reason': crimeReason,
      'image_url': imageUrl,
      'threat_level': 'High',
    });
  }
}
