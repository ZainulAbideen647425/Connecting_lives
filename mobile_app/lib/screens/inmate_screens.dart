import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n.dart';
import '../models.dart';
import '../services/app_service.dart';
import '../widgets/common.dart';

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
  final Set<String> _read = {};
  String? _selectedId;

  Future<void> _loadRead() async {
    try {
      final p = await SharedPreferences.getInstance();
      final ids = p.getStringList('read_${widget.user.uid}') ?? [];
      if (mounted) setState(() => _read.addAll(ids));
    } catch (_) {}
  }

  Future<void> _markRead(String id) async {
    if (_read.contains(id)) return;
    setState(() => _read.add(id));
    try {
      final p = await SharedPreferences.getInstance();
      await p.setStringList('read_${widget.user.uid}', _read.toList());
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    AppService.instance.registerPushToken(widget.user.uid);
    _idleCheck();
    _loadRead();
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

  void _open(BuildContext context, Message m, bool wide) {
    _markRead(m.id);
    if (wide) {
      setState(() => _selectedId = m.id);
    } else {
      Navigator.push(context, MaterialPageRoute(builder: (_) => Scaffold(
        appBar: AppBar(title: Text(tr('inbox'))),
        body: Padding(padding: const EdgeInsets.all(16), child: ReadingPane(message: m)),
      )));
    }
  }

  @override
  Widget build(BuildContext context) {
    final inmateId = widget.user.inmateId;
    return PopScope(
      canPop: false,
      child: Listener(
        onPointerDown: (_) => _lastTouch = DateTime.now(),
        child: Scaffold(
          backgroundColor: brandColor,
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(children: [
                // Header: who is logged in, language, sign out. No settings or links (kiosk).
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
                  child: Row(children: [
                    InitialsAvatar(widget.user.name, size: 52),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(widget.user.name,
                            style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w700)),
                        Text('${widget.user.inmateId ?? ''} · ${tr('auto_logout')}',
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Color(0xFFB9DCC5), fontSize: 15)),
                      ]),
                    ),
                    const LanguageButton(),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Color(0xFF2E6B48), width: 2),
                        minimumSize: const Size(56, 56),
                        textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                      ),
                      icon: const Icon(Icons.logout),
                      label: Text(tr('logout')),
                      onPressed: _confirmLogout,
                    ),
                  ]),
                ),
                Expanded(
                  child: inmateId == null
                      ? _whiteBox(Center(child: Text(tr('account_missing'))))
                      : StreamBuilder<List<Message>>(
                          stream: AppService.instance.watchInbox(inmateId),
                          builder: (context, snap) {
                            if (snap.hasError) return _whiteBox(Center(child: Text(friendlyError(snap.error!))));
                            if (!snap.hasData) return _whiteBox(const Center(child: CircularProgressIndicator()));
                            final list = snap.data!;
                            // In-app notification when a new approved message arrives.
                            if (_knownCount >= 0 && list.length > _knownCount) {
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (mounted) showSnack(context, '${tr('notifications')}: ${list.first.senderName}');
                              });
                            }
                            _knownCount = list.length;
                            if (list.isEmpty) {
                              return _whiteBox(Center(
                                child: Text(tr('inbox_empty'), style: const TextStyle(fontSize: 22, color: mutedInk)),
                              ));
                            }
                            return LayoutBuilder(builder: (context, c) {
                              final wide = c.maxWidth >= 820;
                              final unread = list.where((m) => !_read.contains(m.id)).length;
                              final inbox = _whiteBox(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                Row(children: [
                                  Text(tr('inbox'),
                                      style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: inkColor)),
                                  const Spacer(),
                                  if (unread > 0)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                                      decoration: BoxDecoration(color: brandMid, borderRadius: BorderRadius.circular(99)),
                                      child: Text('$unread ${tr('new_count')}',
                                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
                                    ),
                                ]),
                                const SizedBox(height: 12),
                                Expanded(
                                  child: ListView.separated(
                                    itemCount: list.length,
                                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                                    itemBuilder: (context, i) {
                                      final m = list[i];
                                      final sel = wide && m.id == _selectedId;
                                      final isNew = !_read.contains(m.id);
                                      return Material(
                                        color: sel ? brandMint : Colors.white,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(18),
                                          side: BorderSide(color: sel ? brandMid : lineColor, width: 2),
                                        ),
                                        child: InkWell(
                                          borderRadius: BorderRadius.circular(18),
                                          onTap: () => _open(context, m, wide),
                                          child: Padding(
                                            padding: const EdgeInsets.all(16),
                                            child: Row(children: [
                                              InitialsAvatar(m.senderName),
                                              const SizedBox(width: 14),
                                              Expanded(
                                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                                  Text(m.senderName,
                                                      style: TextStyle(
                                                        fontSize: 19,
                                                        fontWeight: isNew ? FontWeight.w800 : FontWeight.w500,
                                                        color: inkColor,
                                                      )),
                                                  const SizedBox(height: 2),
                                                  Text(timeAgo(m.decidedAt ?? m.createdAt),
                                                      style: const TextStyle(fontSize: 15, color: mutedInk)),
                                                ]),
                                              ),
                                              if (isNew)
                                                Container(
                                                  width: 14,
                                                  height: 14,
                                                  decoration: const BoxDecoration(color: Color(0xFFD97706), shape: BoxShape.circle),
                                                ),
                                            ]),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ]));
                              if (!wide) return inbox;
                              final idx = list.indexWhere((m) => m.id == _selectedId);
                              final current = idx >= 0 ? list[idx] : null;
                              return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                SizedBox(width: 400, child: inbox),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: _whiteBox(
                                    current == null
                                        ? Center(child: Text(tr('select_message'),
                                            style: const TextStyle(fontSize: 22, color: mutedInk)))
                                        : ReadingPane(
                                            key: ValueKey(current.id),
                                            message: current,
                                            onPrev: idx > 0 ? () => _open(context, list[idx - 1], true) : null,
                                            onNext: idx < list.length - 1 ? () => _open(context, list[idx + 1], true) : null,
                                          ),
                                    padding: 32,
                                  ),
                                ),
                              ]);
                            });
                          },
                        ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

Widget _whiteBox(Widget child, {double padding = 20}) => Container(
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24)),
      child: child,
    );

/// Large, easy-to-read view of one approved message, with a Read aloud button.
class ReadingPane extends StatefulWidget {
  final Message message;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;
  const ReadingPane({super.key, required this.message, this.onPrev, this.onNext});
  @override
  State<ReadingPane> createState() => _ReadingPaneState();
}

class _ReadingPaneState extends State<ReadingPane> {
  final FlutterTts _tts = FlutterTts();
  bool _speaking = false;

  @override
  void initState() {
    super.initState();
    _tts.setCompletionHandler(() {
      if (mounted) setState(() => _speaking = false);
    });
    _tts.setCancelHandler(() {
      if (mounted) setState(() => _speaking = false);
    });
  }

  @override
  void dispose() {
    _tts.stop();
    super.dispose();
  }

  Future<void> _toggleSpeak() async {
    try {
      if (_speaking) {
        await _tts.stop();
        setState(() => _speaking = false);
        return;
      }
      setState(() => _speaking = true);
      // Roman Urdu reads best with an Urdu or Hindi voice if the tablet has one.
      final hasUrdu = (await _tts.isLanguageAvailable('ur-PK')) == true;
      await _tts.setLanguage(isUrdu && hasUrdu ? 'ur-PK' : 'en-US');
      await _tts.setSpeechRate(0.45);
      await _tts.speak(widget.message.text);
    } catch (e) {
      if (mounted) {
        setState(() => _speaking = false);
        showSnack(context, friendlyError(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.message;
    final hasNav = widget.onPrev != null || widget.onNext != null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 16,
        runSpacing: 12,
        children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(tr('message_from'), style: const TextStyle(fontSize: 17, color: mutedInk)),
            Text(m.senderName, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: inkColor)),
            Text('${timeAgo(m.decidedAt ?? m.createdAt)} · ${tr('approved_by_office')}',
                style: const TextStyle(fontSize: 16, color: mutedInk)),
          ]),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: _speaking ? const Color(0xFFB45309) : brandMid,
              minimumSize: const Size(64, 64),
              padding: const EdgeInsets.symmetric(horizontal: 26),
              textStyle: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            ),
            icon: Icon(_speaking ? Icons.stop_circle_outlined : Icons.volume_up, size: 28),
            label: Text(_speaking ? tr('stop_reading') : tr('read_aloud')),
            onPressed: _toggleSpeak,
          ),
        ],
      ),
      const SizedBox(height: 24),
      Expanded(
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SelectableText(m.text, style: const TextStyle(fontSize: 28, height: 1.6, color: inkColor)),
            if (m.imageUrl != null) ...[
              const SizedBox(height: 16),
              ClipRRect(borderRadius: BorderRadius.circular(16), child: Image.network(m.imageUrl!)),
            ],
          ]),
        ),
      ),
      if (hasNav) ...[
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size(64, 68), textStyle: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600)),
              onPressed: widget.onPrev,
              child: Text(tr('previous')),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(64, 68), textStyle: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600)),
              onPressed: widget.onNext,
              child: Text(tr('next_message')),
            ),
          ),
        ]),
      ],
    ]);
  }
}
