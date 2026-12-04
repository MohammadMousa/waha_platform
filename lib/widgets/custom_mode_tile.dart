import 'package:flutter/material.dart';

import '../data/catalog/offline_level.dart';
import '../l10n/generated/app_localizations.dart';
import '../services/auto_restart_service.dart';
import '../services/local_prefs.dart';
import '../services/trace_log.dart';

String offlineLevelText(AppLocalizations l, OfflineLevel v) => switch (v) {
      OfflineLevel.off => l.offlineLevelOff,
      OfflineLevel.caching => l.offlineLevelCaching,
      OfflineLevel.full => l.offlineLevelFull,
    };

/// Settings control for Custom Mode: when on, this device uses its own
/// offline mode instead of the server's `offline_mode`. Every change is
/// confirmed and applied by restarting the app, so no part of the app keeps
/// running in the old mode.
class CustomModeTile extends StatelessWidget {
  const CustomModeTile({super.key});

  Future<void> _apply(BuildContext context, OfflineLevel? custom) async {
    final l = AppLocalizations.of(context)!;
    final server = LocalPrefs.serverOfflineLevel;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.customModeConfirmTitle),
        content: Text(l.customModeConfirmBody(offlineLevelText(l, custom ?? server))),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel)),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l.customModeRestart)),
        ],
      ),
    );
    if (ok != true) return;
    await LocalPrefs.setCustomOfflineLevel(custom);
    TraceLog.log(custom == null
        ? 'CUSTOM MODE: off, following the server (${server.name})'
        : 'CUSTOM MODE: ${custom.name} on this device (server: ${server.name})');
    // Android writes preferences to disk in the background; give it a moment
    // before the process is ended, so the choice survives the restart.
    await Future<void>.delayed(const Duration(milliseconds: 500));
    await AutoRestartService.instance.restartNow('Custom Mode changed');
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final custom = LocalPrefs.customOfflineLevel;
    final server = LocalPrefs.serverOfflineLevel;
    return Card(
      child: Column(
        children: [
          SwitchListTile(
            secondary: const Icon(Icons.tune),
            title: Text(l.customModeTitle),
            subtitle: Text(custom == null
                ? l.customModeOffSubtitle(offlineLevelText(l, server))
                : l.customModeOnSubtitle(
                    offlineLevelText(l, custom), offlineLevelText(l, server))),
            value: custom != null,
            // Turning it on starts from the server's current mode.
            onChanged: (on) => _apply(context, on ? server : null),
          ),
          if (custom != null)
            ListTile(
              title: Text(l.customModeLevel),
              trailing: DropdownButton<OfflineLevel>(
                value: custom,
                items: [
                  for (final v in OfflineLevel.values)
                    DropdownMenuItem(value: v, child: Text(offlineLevelText(l, v))),
                ],
                onChanged: (v) {
                  if (v != null && v != custom) _apply(context, v);
                },
              ),
            ),
        ],
      ),
    );
  }
}
