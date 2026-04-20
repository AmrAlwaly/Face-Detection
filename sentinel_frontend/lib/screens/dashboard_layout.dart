import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/app_theme.dart';
import '../providers/app_state.dart';
import 'mission_control_screen.dart';
import 'control_panel_screen.dart';
import 'smart_search_screen.dart';

class DashboardLayout extends StatelessWidget {
  const DashboardLayout({super.key});

  @override
  Widget build(BuildContext context) {
    // تجميع الشاشات وتجهيزها في ثابت لتخفيف عملية الاستدعاء في الذاكرة
    const screens = [
      MissionControlScreen(),
      SmartSearchScreen(),
      Center(child: Text("Suspect Tracking - In Development", style: TextStyle(color: Colors.white))),
      ControlPanelScreen(),
    ];

    return Scaffold(
      body: Row(
        children: [
          Expanded(
            child: Consumer<AppState>(
              builder: (context, state, _) {
                // استخدام هذه الأداة يسمح بتعديل الصفحات المفتوحة دون إنهاء الجلسة البرمجية الحالية 
                // مهم لكي لا ينقطع البث اللحظي للكاميرة عن صفحة أخرى بمجرد مغادرتك لها!
                return IndexedStack(
                  index: state.currentMenuIndex,
                  children: screens,
                );
              },
            ),
          ),
          
          // الشريط المظلم الحاوي على خيارات تحكم النظام في الواجهة الجانبية اليمنى
          Container(
            width: 250, 
            color: AppTheme.background,
            child: Column( 
              children: [
                const SizedBox(height: 40),
                const Text("SENTINEL-01", style: TextStyle(color: AppTheme.neonGreen, fontSize: 24, fontWeight: FontWeight.bold, letterSpacing: 2)),
                const Text("ACTIVE SESSION", style: TextStyle(color: Colors.grey, fontSize: 12)),
                const SizedBox(height: 60),
                
                // تعريف الروابط للتبديل بين الوحدات البرمجية التشغيلية في التطبيق
                _buildNavItem(context, icon: Icons.videocam, label: "Live Surveillance", index: 0),
                _buildNavItem(context, icon: Icons.manage_search, label: "Smart Search", index: 1),
                _buildNavItem(context, icon: Icons.person_search, label: "Suspect Tracking", index: 2),
                _buildNavItem(context, icon: Icons.tune, label: "Control Panel", index: 3),
                
                const Spacer(), 
                
                // زر الطوارئ الحمراء المحاكي للتصميم ويصلح لتضمين أوامر لإيقاف الرصد
                InkWell(
                  onTap: () {
                  },
                  child: Container(
                     padding: const EdgeInsets.symmetric(vertical: 16),
                     margin: const EdgeInsets.symmetric(horizontal: 24),
                     decoration: const BoxDecoration(color: AppTheme.neonRed, borderRadius: BorderRadius.all(Radius.circular(8))),
                     child: const Center(child: Text("EMERGENCY HALT", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                  ),
                ),
                const SizedBox(height: 40), 
              ],
            ),
          )
        ],
      ),
    );
  }

  Widget _buildNavItem(BuildContext context, {required IconData icon, required String label, required int index}) {
    final state = Provider.of<AppState>(context);
    
    // مراقبة التطابق: لتطبيق التصميم المنير على التبويبة النشطة حاليا
    final isSelected = state.currentMenuIndex == index;

    return InkWell(
      onTap: () => state.setNavIndex(index), 
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 24),
        color: isSelected ? AppTheme.surface : Colors.transparent, 
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end, 
          children: [
            Text(label, style: TextStyle(color: isSelected ? AppTheme.neonGreen : Colors.white70, fontSize: 16)),
            const SizedBox(width: 16),
            Icon(icon, color: isSelected ? AppTheme.neonGreen : Colors.white70),
          ],
        ),
      ),
    );
  }
}
