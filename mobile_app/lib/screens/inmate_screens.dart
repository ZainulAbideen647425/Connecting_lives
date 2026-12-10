import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../models.dart';
import '../services/app_service.dart';
import '../widgets/common.dart';
import 'family_screens.dart' show MessageDetailScreen;

/// Inmate tablet home ("locked mode").
///
/// - Hides the Android status/navigation bars (immersive mode).
/// - Blocks the back button so the inmate cannot leave the inbox.
/// - Shows ONLY approved messages (also enforced by Firestore rules).
/// - Logs out automatically after 10 minutes without a touch.
///
/// For full kiosk lock on a real tablet, also turn on Android
/// "App pinning" (Settings > Security > App pinning). See README.md.
class InmateHome extends StatefulWidget {
  final AppUser user;
  const InmateHome({super.key, required this.user});
  @override
  State<InmateHome> createState() => _InmateHomeState();
}

class _InmateHomeState extends State<InmateHome> {
  static const _idleLimit = Duration(minutes: 10);
  DateTime _lastTouch = DateTime.now();
  int _knownCount = -1;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    AppService.instance.registerPushToken(widget.user.uid);
    _idleCheck();
  }

  Future<void> _idleCheck() async {
    while (mounted) {
      await Future.delayed(const Duration(seconds: 30));
      if (mounted && DateTime.now().difference(_lastTouch) > _idleLimit) {
        await AppService.instance.logout();
        return;
      }
    }
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  Future<void> _confirmLogout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        content: Text(tr('confirm_logout')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('yes'))),
        ],
      ),
    );
    if (ok == true) await AppService.instance.logout();
  }

  @override
  Widget build(BuildContext context) {
    final inmateId = widget.user.inmateId;
    return PopScope(
      canPop: false,
      child: Listener(
        onPointerDown: (_) => _lastTouch = DateTime.now(),
        child: Scaffold(
          appBar: AppBar(
            automaticallyImplyLeading: false,
            title: Text('${tr('inbox')} · ${widget.user.name}'),
            actions: [
              const LanguageButton(),
              IconButton(icon: const Icon(Icons.logout), tooltip: tr('logout'), onPressed: _confirmLogout),
            ],
          ),
          body: inmateId == null
              ? Center(child: Text(tr('account_missing')))
              : StreamBuilder<List<Message>>(
                  stream: AppService.instance.watchInbox(inmateId),
                  builder: (context, snap) {
                    if (snap.hasError) return Center(child: Text(friendlyError(snap.error!)));
                    if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                    final list = snap.data!;
                    // In-app notification when a new approved message arrives.
                    if (_knownCount >= 0 && list.length > _knownCount) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) showSnack(context, '${tr('notifications')}: ${list.first.senderName}');
                      });
                    }
                    _knownCount = list.length;
                    if (list.isEmpty) return Center(child: Text(tr('inbox_empty')));
                    return ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: list.length,
                      itemBuilder: (context, i) {
                        final m = list[i];
                        return Card(
                          child: ListTile(
                            leading: const CircleAvatar(child: Icon(Icons.mail_outline)),
                            title: Text('${tr('from')}: ${m.senderName}'),
                            subtitle: Text(m.text, maxLines: 2, overflow: TextOverflow.ellipsis),
                            trailing: Text(formatDate(m.decidedAt ?? m.createdAt), style: const TextStyle(fontSize: 11)),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => MessageDetailScreen(message: m)),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
        ),
      ),
    );
  }
}
