import 'package:flutter/material.dart';

import '../data/catalog/offline_level.dart';
import '../l10n/generated/app_localizations.dart';
import '../data/sync/sync_service.dart';
import '../services/local_prefs.dart';
import '../services/trace_log.dart';
import 'run_result_text.dart';

String offlineLevelText(AppLocalizations l, OfflineLevel v) => switch (v) {
      OfflineLevel.off => l.offlineLevelOff,
      OfflineLevel.caching => l.offlineLevelCaching,
      OfflineLevel.full => l.offlineLevelFull,
    };

/// Settings control for Custom Mode: when on, this device uses its own
/// offline mode instead of the server's `offline_mode`.
///
/// Turning the switch on only shows the mode list: nothing is saved until a
/// mode is picked. A picked mode, or turning the switch off, applies at once
/// with no restart, the same way a new server value is taken up.
class CustomModeTile extends StatefulWidget {
  const CustomModeTile({super.key});

  @override
  State<CustomModeTile> createState() => _CustomModeTileState();
}

class _CustomModeTileState extends State<CustomModeTile> {
  // Switch turned on, no mode picked yet: shows the list, saves nothing.
  bool _choosing = false;

  Future<void> _apply(OfflineLevel? custom) async {
    final l = AppLocalizations.of(context)!;
    final server = LocalPrefs.serverOfflineLevel;
    await LocalPrefs.setCustomOfflineLevel(custom);
    TraceLog.log(custom == null
        ? 'CUSTOM MODE: off, following the server (${server.name})'
        : 'CUSTOM MODE: ${custom.name} on this device (server: ${server.name})');
    SyncService.instance.applyModeChange();
    if (!mounted) return;
    setState(() => _choosing = false);
    showResultToast(l.customModeApplied(offlineLevelText(l, custom ?? server)));
  }

  void _onSwitch(bool on) {
    if (on) {
      setState(() => _choosing = true);
    } else if (LocalPrefs.customOfflineLevel != null) {
      _apply(null);
    } else {
      setState(() => _choosing = false); // nothing was saved: just close the list
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final custom = LocalPrefs.customOfflineLevel;
    final server = LocalPrefs.serverOfflineLevel;
    final on = custom != null || _choosing;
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
            value: on,
            onChanged: _onSwitch,
          ),
          if (on)
            ListTile(
              title: Text(l.customModeLevel),
              trailing: DropdownButton<OfflineLevel>(
                // Empty until a mode is picked, so every choice is a real pick.
                value: custom,
                hint: Text(l.customModePick),
                items: [
                  for (final v in OfflineLevel.values)
                    DropdownMenuItem(value: v, child: Text(offlineLevelText(l, v))),
                ],
                onChanged: (v) {
                  if (v != null && v != custom) _apply(v);
                },
              ),
            ),
        ],
      ),
    );
  }
}
