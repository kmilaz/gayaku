import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/auth_service.dart';
import '../theme/app_theme.dart';

class GreetingHeader extends StatelessWidget {
  const GreetingHeader({super.key});

  static String greetingFor(DateTime now) {
    final hour = now.hour;
    if (isIndonesian) {
      if (hour < 12) return 'Selamat Pagi,';
      if (hour < 17) return 'Selamat Siang,';
      return 'Selamat Malam,';
    }
    if (hour < 12) return 'Good Morning,';
    if (hour < 17) return 'Good Afternoon,';
    return 'Good Evening,';
  }

  static String dateLabelFor(DateTime now) {
    final dayNames = isIndonesian
        ? const ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu']
        : const [
            'Monday',
            'Tuesday',
            'Wednesday',
            'Thursday',
            'Friday',
            'Saturday',
            'Sunday',
          ];
    final monthNames = isIndonesian
        ? const [
            'Januari',
            'Februari',
            'Maret',
            'April',
            'Mei',
            'Juni',
            'Juli',
            'Agustus',
            'September',
            'Oktober',
            'November',
            'Desember',
          ]
        : const [
            'January',
            'February',
            'March',
            'April',
            'May',
            'June',
            'July',
            'August',
            'September',
            'October',
            'November',
            'December',
          ];
    return '${dayNames[now.weekday - 1]}, ${now.day} ${monthNames[now.month - 1]}';
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    return ValueListenableBuilder<String>(
      valueListenable: globalLanguage,
      builder: (context, _, _) => Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dateLabelFor(DateTime.now()),
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    height: 18 / 13,
                    color: palette.inkMuted,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  greetingFor(DateTime.now()),
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    height: 18 / 13,
                    color: palette.inkMuted,
                  ),
                ),
                const SizedBox(height: 2),
                // ValueListenableBuilder akan otomatis mendeteksi perubahan nama seketika!
                ValueListenableBuilder<String>(
                  valueListenable: globalUserName,
                  builder: (context, currentName, child) {
                    return Text(
                      currentName.isNotEmpty ? currentName : 'User',
                      style: GoogleFonts.bricolageGrotesque(
                        fontSize: 32,
                        height: 38 / 32,
                        fontWeight: FontWeight.bold,
                        color: palette.ink,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
