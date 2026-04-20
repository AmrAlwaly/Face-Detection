import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../core/app_theme.dart';
import '../providers/app_state.dart';
import '../services/target_service.dart';

class ControlPanelScreen extends StatefulWidget {
  const ControlPanelScreen({super.key});

  @override
  State<ControlPanelScreen> createState() => _ControlPanelScreenState();
}

class _ControlPanelScreenState extends State<ControlPanelScreen> {
  // Suspect Registration State
  final _nameController = TextEditingController();
  final _crimeController = TextEditingController();
  String _threatLevel = "Low";
  
  // --- WEB COMPATIBILITY: Store bytes instead of File ---
  Uint8List? _suspectBytes;
  String? _fileName;

  // New Camera State
  final _camNameController = TextEditingController();
  final _camUrlController = TextEditingController();
  final _camLocationController = TextEditingController();

  final _targetService = TargetService(backendUrl: "http://127.0.0.1:8000");

  Future<void> _pickSuspectPhoto() async {
    final XFile? picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked != null) {
      // Read bytes asynchronously to keep the UI responsive
      final bytes = await picked.readAsBytes();
      setState(() {
        _suspectBytes = bytes;
        _fileName = picked.name;
      });
    }
  }

  Future<void> _registerSuspect() async {
    if (_suspectBytes == null || _nameController.text.isEmpty) return;
    
    // Show loading
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Enrolling suspect into Neural DB..."), backgroundColor: AppTheme.neonGreen)
    );
    
    final result = await _targetService.registerTarget(
      name: _nameController.text,
      threatLevel: _threatLevel,
      imageBytes: _suspectBytes!,
      filename: _fileName ?? "suspect.jpg",
    );

    if (result['status'] == 'success') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Target Successfully Logged."), backgroundColor: AppTheme.neonGreen)
      );
      setState(() {
        _nameController.clear();
        _crimeController.clear();
        _suspectBytes = null;
        _fileName = null;
      });
    }
  }

  Future<void> _addNewCamera() async {
    if (_camNameController.text.isEmpty || _camUrlController.text.isEmpty) return;
    
    await _targetService.addCamera(
      name: _camNameController.text,
      location: _camLocationController.text,
      url: _camUrlController.text,
    );
    
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("New Camera Node Online."), backgroundColor: AppTheme.neonGreen)
    );
    _camNameController.clear();
    _camUrlController.clear();
    _camLocationController.clear();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildMetricsHeader(context),
          const SizedBox(height: 32),
          
          Expanded(
            child: Row(
              children: [
                _buildTargetRegistrationForm(),
                const SizedBox(width: 32),
                _buildDeviceManagement(),
              ],
            )
          )
        ],
      )
    );
  }

  Widget _buildMetricsHeader(BuildContext context) {
    return Consumer<AppState>(
      builder: (ctx, state, child) => Row(
        children: [
          _buildMetricCard("Network Latency", "${state.avgInferenceLatency.toStringAsFixed(0)}ms", state.avgInferenceLatency / 400), 
          const SizedBox(width: 16),
          _buildMetricCard("Memory Bank", "${state.ramUsage}%", state.ramUsage / 100),
          const SizedBox(width: 16),
          _buildMetricCard("Neural Load", "${state.cpuUsage}%", state.cpuUsage / 100),
        ],
      ),
    );
  }

  Widget _buildTargetRegistrationForm() {
    return Expanded(
      flex: 2, 
      child: Container(
         padding: const EdgeInsets.all(24),
         decoration: BoxDecoration(color: AppTheme.surface, borderRadius: BorderRadius.circular(16)),
         child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
                const Text("TARGET ENROLLMENT", style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold, letterSpacing: 1.5)),
                const SizedBox(height: 24),
                TextField(controller: _nameController, decoration: const InputDecoration(labelText: "Full Name", border: OutlineInputBorder())),
                const SizedBox(height: 16),
                TextField(controller: _crimeController, decoration: const InputDecoration(labelText: "Crime / Reason", border: OutlineInputBorder())),
                const SizedBox(height: 24),
                
                GestureDetector(
                   onTap: _pickSuspectPhoto,
                   child: Container(
                      height: 120,
                      width: double.infinity,
                      decoration: BoxDecoration(color: AppTheme.background, border: Border.all(color: Colors.white12)),
                      child: _suspectBytes == null 
                        ? const Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [Icon(Icons.add_a_photo, color: Colors.grey), Text("Photo Required", style: TextStyle(color: Colors.grey))]
                          )
                        : Image.memory(_suspectBytes!, fit: BoxFit.contain), // Use Image.memory for WEB support
                   ),
                ),
                const SizedBox(height: 24),
                
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text("Enable AI Tracking", style: TextStyle(color: Colors.grey)),
                    Consumer<AppState>(
                      builder: (context, state, child) => Switch(
                        value: state.isTrackingEnabled, 
                        onChanged: (val) {
                          state.setTracking(val);
                          _targetService.toggleTracking(val);
                        },
                        activeColor: AppTheme.neonGreen,
                      ),
                    )
                  ],
                ),
                
                const Spacer(),
                SizedBox(
                   width: double.infinity,
                   child: ElevatedButton(
                      onPressed: _registerSuspect, 
                      style: ElevatedButton.styleFrom(backgroundColor: AppTheme.neonRed),
                      child: const Text("COMMIT TO MATRIX", style: TextStyle(fontWeight: FontWeight.bold))
                   ),
                )
            ]
         )
      ),
    );
  }

  Widget _buildDeviceManagement() {
     return Expanded(
        flex: 3, 
        child: Column(
          children: [
            Container(
               padding: const EdgeInsets.all(24),
               decoration: BoxDecoration(color: AppTheme.surface, borderRadius: BorderRadius.circular(16)),
               child: Column(
                 crossAxisAlignment: CrossAxisAlignment.start,
                 children: [
                   const Text("ADD SYSTEM NODE", style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold)),
                   const SizedBox(height: 16),
                   Row(
                     children: [
                       Expanded(child: TextField(controller: _camNameController, decoration: const InputDecoration(hintText: "Cam Name"))),
                       const SizedBox(width: 12),
                       Expanded(child: TextField(controller: _camUrlController, decoration: const InputDecoration(hintText: "RTSP / IP URL"))),
                       const SizedBox(width: 12),
                       ElevatedButton(onPressed: _addNewCamera, child: const Icon(Icons.add)),
                     ],
                   )
                 ],
               ),
            ),
            const SizedBox(height: 24),
            Expanded(
              child: Container(
                 width: double.infinity,
                 padding: const EdgeInsets.all(24),
                 decoration: BoxDecoration(color: AppTheme.surface, borderRadius: BorderRadius.circular(16)),
                 child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                       const Text("NODE TOPOLOGY", style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                       const SizedBox(height: 20),
                       Expanded(
                         child: ListView(
                           children: [
                             _cameraListItem("Entryway Alpha", "192.168.1.101", true),
                             _cameraListItem("Local Station", "Webcam 0", true),
                             _cameraListItem("Vault Access", "192.168.1.204", false),
                           ],
                         ),
                       )
                    ]
                 )
              ),
            ),
          ],
        )
     );
  }

  Widget _buildMetricCard(String title, String value, double percent) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: const Border(top: BorderSide(color: AppTheme.neonGreen, width: 2)),
        ),
        child: Column(
          children: [
            Text(title, style: const TextStyle(color: Colors.grey)),
            const SizedBox(height: 8),
            Text(value, style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            LinearProgressIndicator(value: percent.clamp(0, 1), backgroundColor: AppTheme.background, color: AppTheme.neonGreen),
          ],
        )
      )
    );
  }

  Widget _cameraListItem(String name, String ip, bool online) {
     return Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: AppTheme.background, borderRadius: BorderRadius.circular(8)),
        child: Row(
           children: [
             Icon(Icons.circle, color: online ? AppTheme.neonGreen : AppTheme.neonRed, size: 8),
             const SizedBox(width: 16),
             Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
             const Spacer(),
             Text(ip, style: const TextStyle(color: Colors.grey, fontSize: 10)),
           ]
        ),
     );
  }
}
