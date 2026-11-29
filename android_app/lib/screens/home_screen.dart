import 'package:flutter/material.dart';
import 'certificate_form.dart';
import 'routine_form.dart';
import 'testimonial_form.dart';
import 'custom_template_home.dart';
import '../services/theme_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final themeService = ThemeService();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('RGEN Pro'),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'Toggle Light/Dark/System',
            icon: Icon(
              themeService.mode == ThemeMode.light
                  ? Icons.light_mode
                  : themeService.mode == ThemeMode.dark
                      ? Icons.dark_mode
                      : Icons.brightness_auto,
            ),
            onPressed: () {
              if (themeService.mode == ThemeMode.system) {
                setState(() => themeService.setMode(ThemeMode.light));
              } else if (themeService.mode == ThemeMode.light) {
                setState(() => themeService.setMode(ThemeMode.dark));
              } else {
                setState(() => themeService.setMode(ThemeMode.system));
              }
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildHeroCard(context),
          const SizedBox(height: 16),
          _buildActionCard(
            context: context,
            title: 'Custom Template Studio — PRO',
            subtitle:
                'Full visual editor + Single & Multi (Bulk) PDF / ZIP / Image generation',
            icon: Icons.dashboard_customize_outlined,
            color: Colors.deepPurple.shade700,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const CustomTemplateHomeScreen(),
              ),
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Official Generators',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          _buildActionCard(
            context: context,
            title: 'Internship Certificate — Single & Bulk',
            subtitle:
                'Official certificate design • CSV/XLSX bulk, merged/separate PDF & images',
            icon: Icons.school_outlined,
            color: Colors.blue.shade700,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const CertificateFormScreen(),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _buildActionCard(
            context: context,
            title: 'Class Routine Designer',
            subtitle:
                'Official routine template + optional class dates, slots, notice & CSV schedule',
            icon: Icons.calendar_month_outlined,
            color: Colors.indigo.shade700,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const RoutineFormScreen(),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _buildActionCard(
            context: context,
            title: 'Testimonial — Single & Bulk',
            subtitle:
                'Official testimonial design • CSV/XLSX bulk, merged/separate PDF & images',
            icon: Icons.workspace_premium_outlined,
            color: Colors.deepPurple.shade700,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => const TestimonialFormScreen(),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Card(
            elevation: 0,
            color: Theme.of(context)
                .colorScheme
                .surfaceContainerHighest
                .withValues(alpha: 0.5),
            child: const Padding(
              padding: EdgeInsets.all(12),
              child: Row(
                children: [
                  Icon(Icons.folder_outlined, color: Colors.grey),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'All generated files are saved to:\n/sdcard/Documents/rgen/',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroCard(BuildContext context) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
            colors: [Colors.blue.shade800, Colors.blue.shade600],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.verified_outlined, color: Colors.white, size: 28),
                SizedBox(width: 8),
                Text(
                  'RGEN Pro',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            SizedBox(height: 8),
            Text(
              'Professional Offline Document Studio\nVector PDF • Custom Templates • বাংলা OCR • Batch Automation',
              style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.3),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionCard({
    required BuildContext context,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 28),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: Colors.grey.shade600,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward_ios, size: 16, color: Colors.grey),
            ],
          ),
        ),
      ),
    );
  }
}
