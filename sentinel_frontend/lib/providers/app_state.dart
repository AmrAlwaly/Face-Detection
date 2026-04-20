import 'package:flutter/material.dart';

class AppState extends ChangeNotifier {
  // --- METRICS ---
  double cpuUsage = 0.0;
  double ramUsage = 0.0;
  double diskUsage = 0.0;
  double avgInferenceLatency = 0.0;
  
  // --- CAMERA FEEDS ---
  Map<String, String> cameraFrames = {};
  Map<String, String> cameraStatuses = {};
  Map<String, double> cameraLatencies = {}; 

  // --- BUSINESS LOGIC ---
  int currentMenuIndex = 0;
  bool isTrackingEnabled = true;
  
  // Storage for the "Wanted List" (Left Sidebar)
  List<Map<String, dynamic>> suspects = [];
  
  // Storage for the "Live Match Engine" (Right Sidebar)
  List<Map<String, dynamic>> recentMatches = [];

  void updateMetrics(Map<String, dynamic> metrics) {
    if (metrics.containsKey('cpu_usage')) cpuUsage = (metrics['cpu_usage'] as num).toDouble();
    if (metrics.containsKey('ram_usage')) ramUsage = (metrics['ram_usage'] as num).toDouble();
    if (metrics.containsKey('disk_usage')) diskUsage = (metrics['disk_usage'] as num).toDouble();
    if (metrics.containsKey('inference_latency')) avgInferenceLatency = (metrics['inference_latency'] as num).toDouble();
    notifyListeners();
  }

  void updateCameraFrame(String cameraId, String base64Frame, double latency) {
    final cleanBase64 = base64Frame.split(',').last;
    cameraFrames[cameraId] = cleanBase64;
    cameraStatuses[cameraId] = "Online";
    cameraLatencies[cameraId] = latency;
    notifyListeners();
  }

  void addMatch(Map<String, dynamic> matchData) {
    // Keep only the last 10 detections for the Match Engine sidebar
    recentMatches.insert(0, matchData);
    if (recentMatches.length > 10) {
      recentMatches.removeLast();
    }
    notifyListeners();
  }

  void setSuspects(List<Map<String, dynamic>> list) {
    suspects = list;
    notifyListeners();
  }

  void setTracking(bool enabled) {
    isTrackingEnabled = enabled;
    notifyListeners();
  }

  void setNavIndex(int index) {
    currentMenuIndex = index;
    notifyListeners();
  }
}
