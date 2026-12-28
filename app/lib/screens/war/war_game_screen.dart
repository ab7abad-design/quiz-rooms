import 'package:material_ui/material_ui.dart';

/// Entry point for the Unity-based War mode inside the existing Quiz Rooms app.
///
/// The Unity project is kept at unity/WarPrototype. The Android Unity-as-a-Library
/// export is the next integration boundary; until that native library is present,
/// this screen deliberately reports that gameplay is not launchable rather than
/// opening a separate app or pretending the Unity runtime is embedded.
class WarGameScreen extends StatelessWidget {
  const WarGameScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Quiz Rooms War'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Container(
              height: 190,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    colors.primaryContainer,
                    colors.secondaryContainer,
                  ],
                ),
              ),
              child: const Center(
                child: Icon(Icons.sports_esports_rounded, size: 82),
              ),
            ),
            const SizedBox(height: 22),
            Text(
              'لعبة الحرب',
              style: theme.textTheme.headlineMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            Text(
              'أصبحت لعبة الحرب جزءًا من قائمة Quiz Rooms، وسيتم تشغيل ساحة Unity داخل التطبيق نفسه بعد إكمال ربط Unity كمكتبة Android.',
              style: theme.textTheme.bodyLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 22),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.integration_instructions_outlined,
                            color: colors.primary),
                        const SizedBox(width: 10),
                        Text('حالة الدمج', style: theme.textTheme.titleMedium),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const _StatusLine(
                      done: true,
                      text: 'إضافة مدخل لعبة الحرب داخل تطبيق Quiz Rooms',
                    ),
                    const _StatusLine(
                      done: true,
                      text: 'الإبقاء على مشروع Unity داخل المستودع نفسه',
                    ),
                    const _StatusLine(
                      done: false,
                      text: 'تصدير Unity بصيغة Android Library وربطه بـ Gradle',
                    ),
                    const _StatusLine(
                      done: false,
                      text: 'تشغيل مشهد الحرب داخل شاشة التطبيق',
                    ),
                    const _StatusLine(
                      done: false,
                      text: 'ربط جلسة اللعب بالغرف والمزامنة',
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'لن يتم فتح تطبيق منفصل. سيبقى Quiz Rooms هو التطبيق الأساسي، وتعمل لعبة الحرب كمشهد Unity مضمّن داخله بعد اكتمال الربط الأصلي.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.done, required this.text});

  final bool done;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            done ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
            size: 20,
            color: done ? colors.primary : colors.outline,
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}
