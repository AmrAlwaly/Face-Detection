import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

class TargetService {
  final String backendUrl; // e.g., http://127.0.0.1:8000
  
  TargetService({required this.backendUrl});

  // Fetch all registered targets from Supabase via Python Bridge
  Future<List<Map<String, dynamic>>> fetchTargets() async {
    try {
      // Reusing the logs endpoint for simplicity in this phase
      final response = await http.get(Uri.parse('$backendUrl/logs?limit=100')); 
      final data = jsonDecode(response.body);
      if (data['status'] == 'success') {
        return List<Map<String, dynamic>>.from(data['data']);
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  // Register a new suspect (Refactored for Flutter Web Compatibility)
  Future<Map<String, dynamic>> registerTarget({
    required String name,
    required String threatLevel,
    required Uint8List imageBytes,
    required String filename,
  }) async {
    try {
      var request = http.MultipartRequest('POST', Uri.parse('$backendUrl/targets/register'));
      
      // Target Metadata
      request.fields['name'] = name;
      request.fields['threat_level'] = threatLevel;
      
      // Biometric Payload (Constructed from bytes to support WEB)
      request.files.add(http.MultipartFile.fromBytes(
        'image', 
        imageBytes,
        filename: filename,
        contentType: MediaType('image', 'jpeg'), // Explicitly set content-type for FastAPI validation
      ));
      
      var response = await request.send();
      var responseData = await response.stream.bytesToString();
      return jsonDecode(responseData);
    } catch (e) {
      return {"status": "error", "message": e.toString()};
    }
  }

  // Add a new camera node
  Future<Map<String, dynamic>> addCamera({
    required String name,
    required String location,
    required String url,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$backendUrl/cameras'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'name': name,
          'location': location,
          'ip_url': url,
        }),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {"status": "error", "message": e.toString()};
    }
  }

  // Toggle Global AI Tracking State
  Future<void> toggleTracking(bool enabled) async {
    try {
      await http.post(Uri.parse('$backendUrl/settings/tracking?enabled=$enabled'));
    } catch (e) {
      print("[API ERROR] Failed to toggle tracking: $e");
    }
  }
}
