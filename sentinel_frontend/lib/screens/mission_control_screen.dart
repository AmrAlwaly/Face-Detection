import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/app_theme.dart';
import '../providers/app_state.dart';

class MissionControlScreen extends StatelessWidget {
  const MissionControlScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24.0), 
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildTopStats(context),
          const SizedBox(height: 24), 
          
          Expanded(
            child: Row( 
              children: [
                // --- STEP 1: LEFT SIDEBAR (WANTED LIST) ---
                _buildSuspectsSidebar(context),
                
                const SizedBox(width: 24),

                // --- STEP 2: CENTER (2x2 CAMERA GRID) ---
                Expanded(
                  flex: 4, 
                  child: Consumer<AppState>(
                    builder: (context, state, child) {
                      if (state.cameraFrames.isEmpty) {
                        return const Center(child: Text("Initializing Neural Visual Hub. Awaiting Streams...", style: TextStyle(color: Colors.grey)));
                      }
                      
                      return GridView.builder(
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2, 
                          crossAxisSpacing: 16,
                          mainAxisSpacing: 16,
                          childAspectRatio: 16/9, 
                        ),
                        itemCount: state.cameraFrames.length,
                        itemBuilder: (context, index) {
                          String camId = state.cameraFrames.keys.elementAt(index);
                          String base64Image = state.cameraFrames[camId]!;
                          double latency = state.cameraLatencies[camId] ?? 0.0;
                          bool isLagging = latency > 300.0;

                          return Container(
                            decoration: BoxDecoration(
                              color: Colors.black, 
                              border: Border.all(color: isLagging ? AppTheme.neonRed : AppTheme.surface),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Stack( 
                                fit: StackFit.expand,
                                children: [
                                  Image.memory(base64Decode(base64Image), fit: BoxFit.cover, gaplessPlayback: true),
                                  
                                  // Camera Info Overlay
                                  Positioned(
                                    top: 16, left: 16,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                      decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(8)),
                                      child: Row(
                                         children: [
                                            Icon(Icons.fiber_manual_record, size: 12, color: AppTheme.neonGreen),
                                            const SizedBox(width: 8),
                                            Text(camId.toUpperCase(), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                                            const SizedBox(width: 12),
                                            Text("${latency.toStringAsFixed(1)}ms", style: TextStyle(color: isLagging ? AppTheme.neonRed : Colors.grey, fontSize: 12)),
                                         ]
                                      )
                                    ),
                                  )
                                ],
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
                
                const SizedBox(width: 24),
                
                // --- STEP 3: RIGHT SIDEBAR (LIVE MATCH ENGINE) ---
                _buildMatchEngineSidebar(context),
              ],
            )
          )
        ],
      )
    );
  }

  Widget _buildSuspectsSidebar(BuildContext context) {
    return Container(
      width: 260,
      decoration: BoxDecoration(color: AppTheme.surface, borderRadius: BorderRadius.circular(16)),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text("WANTED LIST", style: TextStyle(color: AppTheme.neonRed, fontWeight: FontWeight.bold, letterSpacing: 1.2)),
          const Text("TOP PRIORITY TARGETS", style: TextStyle(color: Colors.grey, fontSize: 10)),
          const SizedBox(height: 20),
          Expanded(
            child: Consumer<AppState>(
              builder: (context, state, child) {
                if (state.suspects.isEmpty) {
                  return const Center(child: Text("No targets loaded.", style: TextStyle(color: Colors.white24, fontSize: 12)));
                }
                return ListView.separated(
                  itemCount: state.suspects.length,
                  separatorBuilder: (context, index) => const Divider(color: Colors.white10),
                  itemBuilder: (context, index) {
                    final suspect = state.suspects[index];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        radius: 20,
                        backgroundColor: Colors.black,
                        backgroundImage: suspect['image_url'] != null ? NetworkImage(suspect['image_url']) : null,
                        child: suspect['image_url'] == null ? const Icon(Icons.person, color: Colors.grey) : null,
                      ),
                      title: Text(suspect['name'] ?? "Unknown", style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
                      subtitle: Text(suspect['threat_level'] ?? "Low Risk", style: TextStyle(color: suspect['threat_level'] == 'High' ? AppTheme.neonRed : Colors.grey, fontSize: 11)),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMatchEngineSidebar(BuildContext context) {
    return Container(
      width: 260,
      decoration: BoxDecoration(color: AppTheme.surface, borderRadius: BorderRadius.circular(16)),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text("MATCH ENGINE", style: TextStyle(color: AppTheme.neonGreen, fontWeight: FontWeight.bold, letterSpacing: 1.2)),
          const Text("REAL-TIME RECOGNITION", style: TextStyle(color: Colors.grey, fontSize: 10)),
          const SizedBox(height: 20),
          Expanded(
            child: Consumer<AppState>(
              builder: (context, state, child) {
                if (state.recentMatches.isEmpty) {
                  return const Center(child: Text("Awaiting detections...", style: TextStyle(color: Colors.white24, fontSize: 12)));
                }
                return ListView.builder(
                  itemCount: state.recentMatches.length,
                  itemBuilder: (context, index) {
                    final match = state.recentMatches[index];
                    bool isHighThreat = match['threat_level'] == 'High';
                    return Container(
                      margin: const EdgeInsets.only(bottom: 16),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.black26,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: isHighThreat ? AppTheme.neonRed.withOpacity(0.5) : AppTheme.neonGreen.withOpacity(0.5)),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(2),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(color: isHighThreat ? AppTheme.neonRed : AppTheme.neonGreen, width: 2),
                                ),
                                child: const CircleAvatar(radius: 18, backgroundColor: Colors.black, child: Icon(Icons.person, size: 20, color: Colors.white)),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(match['target_name'] ?? "Unknown", style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                                    Text("${match['similarity_score']}% Match", style: TextStyle(color: isHighThreat ? AppTheme.neonRed : AppTheme.neonGreen, fontSize: 10)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text("LOC: ${match['location'] ?? 'UNK'}", style: const TextStyle(color: Colors.white38, fontSize: 9)),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopStats(BuildContext context) {
    return Consumer<AppState>(
       builder: (context, state, child) {
          return Row(
            children: [
              _statBox("Live Nodes", "${state.cameraFrames.length}", Icons.videocam),
              const SizedBox(width: 16),
              _statBox("Avg Latency", "${state.avgInferenceLatency.toStringAsFixed(0)}ms", Icons.speed, color: state.avgInferenceLatency > 200 ? AppTheme.neonRed : AppTheme.neonGreen), 
              const SizedBox(width: 16),
              _statBox("Wanted Targets", "${state.suspects.length}", Icons.person_search, color: AppTheme.neonRed), 
            ],
          );
       }
    );
  }

  Widget _statBox(String title, String value, IconData icon, {Color color = AppTheme.neonGreen}) {
    return Expanded( 
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border(left: BorderSide(color: color, width: 4)),
        ),
        child: Row(
          children: [
             Icon(icon, color: Colors.grey, size: 30),
             const Spacer(),
             Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                   Text(title, style: const TextStyle(color: Colors.grey, fontSize: 12)),
                   Text(value, style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
                ]
             )
          ]
        ),
      ),
    );
  }
}
