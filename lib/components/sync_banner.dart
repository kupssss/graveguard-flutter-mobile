// ============================================================================
// sync_banner.dart
// Small status strip. Place it at the top of your main screen, for example:
//   Column(children: [const SyncBanner(), Expanded(child: ...)])
// ============================================================================
import 'package:flutter/material.dart';

import 'data.dart';
import 'sync_service.dart';

class SyncBanner extends StatelessWidget {
  const SyncBanner({super.key});

  static const Color _navy = Color(0xFF1A2742);
  static const Color _amber = Color(0xFFB8832E);

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        SyncService.online,
        SyncService.installing,
        SyncService.installProgress,
        SyncService.updateAvailable,
        MemorialRepository.lastSynced,
      ]),
      builder: (context, _) {
        // 1) downloading new records
        if (SyncService.installing.value) {
          final p = SyncService.installProgress.value;
          return _strip(
            color: _navy,
            child: Row(
              children: [
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    p > 0
                        ? 'Updating records and photos… ${(p * 100).round()}%'
                        : 'Updating records…',
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                  ),
                ),
              ],
            ),
          );
        }

        // 2) a newer version is waiting (manual mode, or an automatic download failed)
        if (SyncService.updateAvailable.value != null) {
          return _strip(
            color: _navy,
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'New records are available.',
                    style: TextStyle(color: Colors.white, fontSize: 13),
                  ),
                ),
                TextButton(
                  onPressed: SyncService.dismissUpdate,
                  child: const Text('Later',
                      style: TextStyle(color: Colors.white70)),
                ),
                TextButton(
                  onPressed: SyncService.installUpdate,
                  child: const Text('Update',
                      style: TextStyle(
                          color: Colors.white, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          );
        }

        // 3) offline, showing the saved copy
        if (!SyncService.online.value) {
          return _strip(
            color: _amber,
            child: Text(
              'Offline. Showing saved records '
              '(last synced ${formatSynced(MemorialRepository.lastSynced.value)}).',
              style: const TextStyle(color: Colors.white, fontSize: 13),
            ),
          );
        }

        return const SizedBox.shrink();
      },
    );
  }

  Widget _strip({required Color color, required Widget child}) {
    return Material(
      color: color,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: child,
        ),
      ),
    );
  }
}

