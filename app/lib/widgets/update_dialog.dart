import 'package:flutter/material.dart';

import '../services/update_service.dart';
import '../theme.dart';

/// Показывает диалог с предложением установить новую версию.
/// Возвращает true, если пользователь согласился обновиться.
Future<bool> showUpdateDialog(
  BuildContext context, {
  required UpdateInfo info,
  required UpdateService service,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: JarvisColors.surfaceAlt,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: JarvisColors.cyan.withValues(alpha: 0.25)),
      ),
      title: Row(
        children: [
          const Icon(Icons.system_update_rounded,
              color: JarvisColors.cyan, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Доступно обновление',
              style: TextStyle(
                fontFamily: 'Orbitron',
                fontSize: 15,
                color: JarvisColors.text,
              ),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Версия ${info.versionName} уже готова.',
            style: const TextStyle(fontSize: 15, color: JarvisColors.text),
          ),
          if (info.notes.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              info.notes.trim(),
              style: const TextStyle(
                fontSize: 13,
                height: 1.4,
                color: JarvisColors.muted,
              ),
            ),
          ],
          const SizedBox(height: 12),
          const Text(
            'Файл скачается в браузере. Откройте его и подтвердите установку — '
            'все настройки и история сохранятся.',
            style: TextStyle(
              fontSize: 12,
              height: 1.4,
              color: JarvisColors.muted,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () async {
            await service.skip(info.versionCode);
            if (dialogContext.mounted) Navigator.pop(dialogContext, false);
          },
          child: const Text(
            'ПОЗЖЕ',
            style: TextStyle(color: JarvisColors.muted, letterSpacing: 1),
          ),
        ),
        FilledButton.icon(
          onPressed: () => Navigator.pop(dialogContext, true),
          icon: const Icon(Icons.download_rounded, size: 18),
          label: const Text('СКАЧАТЬ'),
        ),
      ],
    ),
  );
  return result ?? false;
}
