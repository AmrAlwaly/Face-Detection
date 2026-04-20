import 'package:flutter/material.dart';
import '../core/app_theme.dart';

class RedAlertModal extends StatelessWidget {
  final Map<String, dynamic> alertData;

  const RedAlertModal({super.key, required this.alertData});

  @override
  Widget build(BuildContext context) {
    // Backend API now sends accurate percentage format natively (e.g., 99.9)
    final double matchPercent = (alertData['similarity_score'] as num).toDouble();

    return Dialog(
      backgroundColor: Colors.transparent,
      child: Container(
        width: 500, 
        padding: const EdgeInsets.all(24), 
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(16),
          // إيقاد حالة الخطر الحمراء التي تغطي أطراف النافذة
          border: Border.all(color: AppTheme.neonRed, width: 2), 
          // تكوين خيال وهج خلفي ليحاكي تصميم شاشات السينما
          boxShadow: [
            BoxShadow(
              color: AppTheme.neonRed.withOpacity(0.3),
              blurRadius: 30,    
              spreadRadius: 5,   
            )
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min, 
          children: [
            const Icon(Icons.warning_amber_rounded, color: AppTheme.neonRed, size: 60),
            const SizedBox(height: 16), 
            
            const Text(
              "SECURITY TARGET FOUND",
              style: TextStyle(color: AppTheme.neonRed, fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            
            Text(
              "Match detected at ${matchPercent.toStringAsFixed(1)}% via ${alertData['camera_id']}",
              style: const TextStyle(color: Colors.white70, fontSize: 16),
            ),
            const SizedBox(height: 24),
            
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.black26, 
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  // مكان مخصص لسحب صورة الوجه الحية مستقبلاً
                  const CircleAvatar(
                    radius: 40,
                    backgroundColor: Colors.black,
                    child: Icon(Icons.person, size: 40, color: Colors.grey),
                  ),
                  const SizedBox(width: 20),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text("Name: ${alertData['target_name']}", style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
                      const SizedBox(height: 4),
                      Text("Threat Level: ${alertData['threat_level']}", style: const TextStyle(color: AppTheme.neonRed, fontSize: 14)),
                    ],
                  )
                ],
              ),
            ),
            const SizedBox(height: 32),
            
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly, 
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text("Ignore", style: TextStyle(color: Colors.grey, fontSize: 16)),
                ),
                ElevatedButton(
                  onPressed: () {
                     // كود إغلاق النافذة وفتح بروتوكول طلب الفرق الأمنية
                     Navigator.of(context).pop();
                  },
                  // تنبيه بصري مشع للتركيز على أمر المواجهة
                  style: ElevatedButton.styleFrom(backgroundColor: AppTheme.neonRed),
                  child: const Text("DISPATCH TEAM", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ],
            )
          ],
        ),
      ),
    );
  }
}
