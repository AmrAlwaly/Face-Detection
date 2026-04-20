import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../core/app_theme.dart';

class SmartSearchScreen extends StatefulWidget {
  const SmartSearchScreen({super.key});

  @override
  State<SmartSearchScreen> createState() => _SmartSearchScreenState();
}

class _SmartSearchScreenState extends State<SmartSearchScreen> {
  // --- WEB COMPATIBILITY: Store bytes instead of File ---
  Uint8List? _pickedBytes;
  String? _fileName;

  bool _isAnalyzing = false;
  Map<String, dynamic>? _result;
  bool _isFaceMode = true;

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final XFile? pickedFile = await picker.pickImage(source: ImageSource.gallery);
    if (pickedFile != null) {
      // Read bytes asynchronously to keep the UI responsive
      final bytes = await pickedFile.readAsBytes();
      setState(() {
        _pickedBytes = bytes;
        _fileName = pickedFile.name;
        _result = null;
      });
    }
  }

  Future<void> _runAnalysis() async {
    if (_pickedBytes == null) return;
    
    setState(() => _isAnalyzing = true);
    
    // Simulate API delay for a highly complex neural extraction
    await Future.delayed(const Duration(seconds: 2));
    
    // --- MOCK RESULT ---
    setState(() {
      _isAnalyzing = false;
      _result = {
        "status": "Found",
        "name": "Target Alpha-7",
        "match_percent": 94.8,
        "threat_level": "High",
        "last_seen": "Main Entrance - CAM 01",
        "crime": "Unauthorized Access"
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(40),
      child: Column(
        children: [
           const Text("NEURAL SMART SEARCH", style: TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.bold, letterSpacing: 2)),
           const Text("Cross-reference biometric artifacts against the global suspect matrix.", style: TextStyle(color: Colors.grey)),
           const SizedBox(height: 48),
           
           Row(
             crossAxisAlignment: CrossAxisAlignment.start,
             children: [
               // --- SEARCH CONFIGURATION ---
               Expanded(
                 flex: 2,
                 child: Container(
                   padding: const EdgeInsets.all(32),
                   decoration: BoxDecoration(color: AppTheme.surface, borderRadius: BorderRadius.circular(16)),
                   child: Column(
                      children: [
                         Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                               _modeToggle(Icons.face, "Face ID", _isFaceMode, () => setState(() => _isFaceMode = true)),
                               _modeToggle(Icons.fingerprint, "Fingerprint", !_isFaceMode, () => setState(() => _isFaceMode = false)),
                            ]
                         ),
                         const SizedBox(height: 32),
                         
                         GestureDetector(
                           onTap: _pickImage,
                           child: Container(
                             height: 250,
                             width: double.infinity,
                             decoration: BoxDecoration(
                               color: Colors.black26,
                               borderRadius: BorderRadius.circular(12),
                               border: Border.all(color: Colors.white12, width: 2),
                             ),
                             child: _pickedBytes == null 
                               ? const Column(
                                   mainAxisAlignment: MainAxisAlignment.center,
                                   children: [
                                      Icon(Icons.cloud_upload_outlined, color: Colors.grey, size: 48),
                                      SizedBox(height: 12),
                                      Text("Tap to upload biometric data", style: TextStyle(color: Colors.grey)),
                                   ],
                                 )
                               : ClipRRect(
                                   borderRadius: BorderRadius.circular(10),
                                   child: Image.memory(_pickedBytes!, fit: BoxFit.cover), // Use Image.memory for WEB support
                                 ),
                           ),
                         ),

                         const SizedBox(height: 32),
                         
                         SizedBox(
                           width: double.infinity,
                           height: 50,
                           child: ElevatedButton(
                              onPressed: _pickedBytes != null && !_isAnalyzing ? _runAnalysis : null,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _isFaceMode ? AppTheme.neonGreen : AppTheme.neonRed,
                                foregroundColor: Colors.black,
                              ),
                              child: _isAnalyzing 
                                ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                                : const Text("EXECUTE NEURAL SEARCH", style: TextStyle(fontWeight: FontWeight.bold)),
                           )
                         )
                      ]
                   )
                 ),
               ),
               
               const SizedBox(width: 40),

               // --- LUMINOUS RESULT CARD ---
               Expanded(
                 flex: 3,
                 child: _result == null 
                   ? Container(
                       height: 500,
                       decoration: BoxDecoration(
                         border: Border.all(color: Colors.white10),
                         borderRadius: BorderRadius.circular(16),
                       ),
                       child: const Center(child: Text("Awaiting biometric input...", style: TextStyle(color: Colors.white10))),
                     )
                   : _buildLuminousCard(),
               )
             ],
           )
        ]
      )
    );
  }

  Widget _buildLuminousCard() {
    bool isHigh = _result!['threat_level'] == 'High';
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: isHigh ? AppTheme.neonRed : AppTheme.neonGreen, width: 2),
        boxShadow: [
          BoxShadow(
            color: (isHigh ? AppTheme.neonRed : AppTheme.neonGreen).withOpacity(0.1),
            blurRadius: 40,
            spreadRadius: 5,
          )
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(_result!['status'].toUpperCase(), style: TextStyle(color: isHigh ? AppTheme.neonRed : AppTheme.neonGreen, fontWeight: FontWeight.bold, letterSpacing: 2)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(color: isHigh ? AppTheme.neonRed : AppTheme.neonGreen, borderRadius: BorderRadius.circular(4)),
                child: Text("${_result!['match_percent']}% MATCH", style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 12)),
              )
            ],
          ),
          const SizedBox(height: 32),
          Row(
            children: [
              Container(
                height: 120,
                width: 120,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white10),
                ),
                child: const Icon(Icons.person, size: 60, color: Colors.white24),
              ),
              const SizedBox(width: 32),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_result!['name'], style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Text("Crime: ${_result!['crime']}", style: const TextStyle(color: Colors.grey, fontSize: 14)),
                  const SizedBox(height: 4),
                  Text("Last Seen: ${_result!['last_seen']}", style: const TextStyle(color: Colors.white54, fontSize: 12)),
                ],
              )
            ],
          ),
          const SizedBox(height: 40),
          const Divider(color: Colors.white10),
          const SizedBox(height: 24),
          const Text("AI BIOMETRIC SUMMARY", style: TextStyle(color: Colors.grey, fontSize: 10, fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          Row(
            children: [
              _badge("ARC-FACE VECTOR", AppTheme.neonGreen),
              const SizedBox(width: 12),
              _badge("RIDGE-TEMPLATE", Colors.orange),
              const SizedBox(width: 12),
              _badge("THREAT: ${_result!['threat_level']}", isHigh ? AppTheme.neonRed : AppTheme.neonGreen),
            ],
          ),
          const SizedBox(height: 40),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: () {},
              style: OutlinedButton.styleFrom(side: const BorderSide(color: Colors.white12)),
              child: const Text("GENERATE FULL FORENSIC REPORT", style: TextStyle(color: Colors.white)),
            ),
          )
        ],
      ),
    );
  }

  Widget _badge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: color.withOpacity(0.1), border: Border.all(color: color.withOpacity(0.5)), borderRadius: BorderRadius.circular(4)),
      child: Text(text, style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold)),
    );
  }

  Widget _modeToggle(IconData icon, String label, bool active, VoidCallback onTap) {
     return GestureDetector(
       onTap: onTap,
       child: Container(
          width: 120,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
             color: active ? (active && label == "Face ID" ? AppTheme.neonGreen.withOpacity(0.1) : AppTheme.neonRed.withOpacity(0.1)) : Colors.transparent,
             border: Border.all(color: active ? (label == "Face ID" ? AppTheme.neonGreen : AppTheme.neonRed) : Colors.white10),
             borderRadius: BorderRadius.circular(12)
          ),
          child: Column(
             children: [
                Icon(icon, color: active ? (label == "Face ID" ? AppTheme.neonGreen : AppTheme.neonRed) : Colors.grey, size: 32),
                const SizedBox(height: 8),
                Text(label, style: TextStyle(color: active ? (label == "Face ID" ? AppTheme.neonGreen : AppTheme.neonRed) : Colors.grey, fontSize: 12, fontWeight: FontWeight.bold))
             ]
          ),
       ),
     );
  }
}
