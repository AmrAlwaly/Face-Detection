import 'dart:convert';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../providers/app_state.dart';
import '../widgets/red_alert_modal.dart';

class WebSocketService {
  // تصميم مفرد النقطة لمنع استنزاف ذاكرة العميل بأكثر من خط اتصال واحد (Singleton)
  static final WebSocketService _instance = WebSocketService._internal();
  factory WebSocketService() => _instance;
  WebSocketService._internal();

  WebSocketChannel? _channel;
  bool isConnected = false;
  bool _isReconnecting = false;
  int _retryDelay = 2; // بداية العد التنازلي لإعادة الاتصال المتصاعد (Exponential Backoff)

  void connect(String url, BuildContext context) {
    print("[WS] Initiating secure handshake with Neural Hub: $url");
    try {
      _channel = WebSocketChannel.connect(Uri.parse(url));
      
      _channel!.stream.listen(
        (message) {
          // --- DIAGNOSTIC LOG: Print all incoming server signals ---
          print("[WS DIAGNOSTIC] Received message: $message");
          
          isConnected = true;
          _isReconnecting = false;
          _retryDelay = 2; // إعادة ضبط العداد عند نجاح اختراق الاتصال
          
          final data = jsonDecode(message);
          final appState = Provider.of<AppState>(context, listen: false);

          // توجيه هيكلي حاد للبيانات القادمة لعدم تعطيل معالج الرسوميات
          if (data['type'] == 'metrics') {
            appState.updateMetrics(data);
          } 
          else if (data['type'] == 'stream') {
             appState.updateCameraFrame(
                data['camera_id'],
                data['frame'], 
                (data['latency_ms'] as num).toDouble()
             );
          } 
          else if (data['type'] == 'alert') {
             // --- FIX: Populate Match Engine Sidebar ---
             appState.addMatch(data);

             // إطلاق مربع التحذير المنبثق فور التعرف على هدف أمني
             showDialog(
               context: context,
               barrierDismissible: false,
               builder: (ctx) => RedAlertModal(alertData: data),
             );
          }
        },
        onDone: () {
          _handleDisconnect(url, context);
        },
        onError: (error) {
          _handleDisconnect(url, context);
        },
      );
    } catch (e) {
      _handleDisconnect(url, context);
    }
  }

  void _handleDisconnect(String url, BuildContext context) {
      if (_isReconnecting) return;
      
      isConnected = false;
      _isReconnecting = true;
      print("[WS] Neural connection severed natively. Attempting backoff protocol in $_retryDelay seconds...");
      
      Future.delayed(Duration(seconds: _retryDelay), () {
         _retryDelay = (_retryDelay * 2).clamp(2, 60); // الحماية القصوى 60 ثانية لتجنب إنهيار النظام
         connect(url, context);
      });
  }

  void disconnect() {
    _channel?.sink.close();
    isConnected = false;
    _isReconnecting = false;
  }
}
