import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/app_theme.dart';
import 'providers/app_state.dart';
import 'screens/dashboard_layout.dart';
import 'services/websocket_service.dart';
import 'services/target_service.dart';


void main() async {
  // تهيئة المحرك الأساسي قبل طلب البيانات من مصادر خارجية
  WidgetsFlutterBinding.ensureInitialized();

  // الاتصال المباشر بقاعدة بيانات المراقبة
  // استخدام المفتاح العام كتدبير أمني لمنع الواجهة من التعديل العشوائي
  await Supabase.initialize(
    url: 'https://yaxxwizjfywcfyfiginw.supabase.co',
    anonKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InlheHh3aXpqZnl3Y2Z5ZmlnaW53Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzU2NTkwNzIsImV4cCI6MjA5MTIzNTA3Mn0.Q7-AEXG17QZIC_wnf5diE730UIyuvIHW8pA8_8EYELk',
  );

  // تغليف التطبيق بمدير الحالة لتحديث الصور دون إعادة تشغيل التطبيق
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AppState()),
      ],
      child: const SentinelApp(),
    ),
  );
}

class SentinelApp extends StatefulWidget {
  const SentinelApp({super.key});

  @override
  State<SentinelApp> createState() => _SentinelAppState();
}

class _SentinelAppState extends State<SentinelApp> {
  
  @override
  void initState() {
    super.initState();
    // إجبار واجهة العرض على التقاط بث الفيديو بمجرد بدء تشغيل المنصة
    _initializeSystem();
  }

  Future<void> _initializeSystem() async {
    final appState = Provider.of<AppState>(context, listen: false);
    
    // 1. Establish Neural WebSocket Link
    WebSocketService().connect('ws://127.0.0.1:8000/ws/stream', context);
    
    // 2. Sync Suspect Registry from Supabase/Python
    final targetService = TargetService(backendUrl: 'http://127.0.0.1:8000');
    final suspects = await targetService.fetchTargets();
    appState.setSuspects(suspects);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SENTINEL MATRIX',
      debugShowCheckedModeBanner: false, 
      theme: AppTheme.darkTheme,         
      home: const DashboardLayout(),     
    );
  }
}
