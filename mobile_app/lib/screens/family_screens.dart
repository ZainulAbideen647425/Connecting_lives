import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../models.dart';
import '../services/app_service.dart';
import '../widgets/common.dart';

/// Family member's home: tabs for inmates, history and profile.
class FamilyHome extends StatefulWidget {
  final AppUser user;
  const FamilyHome({super.key, required this.user});
  @override
  State<FamilyHome> createState() => _FamilyHomeState();
}

class _FamilyHomeState extends State<FamilyHome> {
  int _tab = 0;
  final Map<String, String> _lastStatus = {};

  @override
  void initState() {
    super.initState();
    AppService.instance.registerPushToken(widget.user.uid);
  }

  /// In-app notification: when a message's status changes while the app is
  /// open, show a snackbar. (Push notifications come from the Cloud Function.)
  void _checkStatusChanges(List<Message> messages) {
    for (final m in messages) {
      final old = _lastStatus[m.id];
      if (old != null && old != m.status && (m.status == 'approved' || m.status == 'rejected')) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) showSnack(context, '${tr('to')} ${m.inmateName}: ${tr(m.status)}');
        });
      }
      _lastStatus[m.id] = m.status;
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      _InmatesTab(user: widget.user),
      _HistoryTab(user: widget.user, onData: _checkStatusChanges),
      ProfileTab(user: widget.user),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(tr('app_name')), actions: const [LanguageButton()]),
      body: pages[_tab],
      floatingActionButton: _tab == 2
          ? null
          : FloatingActionButton.extended(
              icon: const Icon(Icons.edit),
              label: Text(tr('write_message')),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => ComposeScreen(user: widget.user)),
              ),
            ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          NavigationDestination(icon: const Icon(Icons.people_outline), label: tr('my_inmates')),
          NavigationDestination(icon: const Icon(Icons.history), label: tr('history')),
          NavigationDestination(icon: const Icon(Icons.person_outline), label: tr('profile')),
        ],
      ),
    );
  }
}

class _InmatesTab extends StatelessWidget {
  final AppUser user;
  const _InmatesTab({required this.user});

  @override
  Widget build(BuildContext context) {
    final firstName = user.name.trim().split(' ').first;
    return StreamBuilder<List<Inmate>>(
      stream: AppService.instance.watchMyInmates(user.email),
      builder: (context, snap) {
        final header = Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 56),
          decoration: const BoxDecoration(
            color: brandColor,
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${tr('hello')}, $firstName', style: const TextStyle(color: Color(0xFFB9DCC5), fontSize: 14)),
            const SizedBox(height: 4),
            Text(tr('home_title'),
                style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w700, height: 1.3)),
          ]),
        );
        final List<Widget> body;
        if (snap.hasError) {
          body = [_Panel(child: Text(friendlyError(snap.error!)))];
        } else if (!snap.hasData) {
          body = [const _Panel(child: Center(child: CircularProgressIndicator()))];
        } else if (snap.data!.isEmpty) {
          body = [
            _Panel(
              child: Column(children: [
                const Icon(Icons.person_search_outlined, size: 48, color: brandMid),
                const SizedBox(height: 10),
                Text(tr('no_inmates'), textAlign: TextAlign.center, style: const TextStyle(height: 1.5)),
              ]),
            ),
          ];
        } else {
          body = [for (final i in snap.data!) _InmateCard(user: user, inmate: i)];
        }
        return ListView(
          padding: const EdgeInsets.only(bottom: 96),
          children: [
            Stack(clipBehavior: Clip.none, children: [
              header,
              Padding(
                padding: const EdgeInsets.only(top: 96),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(children: body),
                ),
              ),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: const Color(0xFFFFF8E6), borderRadius: BorderRadius.circular(16)),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Icon(Icons.info_outline, color: Color(0xFF5C4410), size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(tr('review_tip'),
                        style: const TextStyle(color: Color(0xFF5C4410), fontSize: 13, height: 1.5)),
                  ),
                ]),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Panel extends StatelessWidget {
  final Widget child;
  const _Panel({required this.child});
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: const [BoxShadow(color: Color(0x1A0B4A26), blurRadius: 20, offset: Offset(0, 6))],
        ),
        child: child,
      );
}

class _InmateCard extends StatelessWidget {
  final AppUser user;
  final Inmate inmate;
  const _InmateCard({required this.user, required this.inmate});
  @override
  Widget build(BuildContext context) {
    final i = inmate;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: _Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            InitialsAvatar(i.name),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(i.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: inkColor)),
                const SizedBox(height: 2),
                Text('${i.inmateNumber} · ${i.jail}${i.block.isEmpty ? '' : ' · ${i.block}'}',
                    style: const TextStyle(color: mutedInk, fontSize: 13)),
              ]),
            ),
          ]),
          const SizedBox(height: 14),
          FilledButton.icon(
            icon: const Icon(Icons.chat_bubble_outline, size: 18),
            label: Text(tr('write_to')),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => ComposeScreen(user: user, preselected: i)),
            ),
          ),
        ]),
      ),
    );
  }
}

class _HistoryTab extends StatelessWidget {
  final AppUser user;
  final void Function(List<Message>) onData;
  const _HistoryTab({required this.user, required this.onData});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Message>>(
      stream: AppService.instance.watchSentMessages(user.uid),
      builder: (context, snap) {
        if (snap.hasError) return Center(child: Text(friendlyError(snap.error!)));
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final list = snap.data!;
        onData(list);
        if (list.isEmpty) return Center(child: Text(tr('no_messages')));
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
          itemCount: list.length,
          itemBuilder: (context, i) {
            final m = list[i];
            return _MessageBubble(message: m);
          },
        );
      },
    );
  }
}

/// One sent message as a chat bubble with its status pill.
class _MessageBubble extends StatelessWidget {
  final Message message;
  const _MessageBubble({required this.message});
  @override
  Widget build(BuildContext context) {
    final m = message;
    final rejected = m.status == 'rejected' && (m.adminRemark ?? '').isNotEmpty;
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 14, left: 28),
          child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Material(
              color: Colors.white,
              borderRadius: const BorderRadiusDirectional.only(
                topStart: Radius.circular(18),
                topEnd: Radius.circular(18),
                bottomStart: Radius.circular(18),
                bottomEnd: Radius.circular(4),
              ).resolve(Directionality.of(context)),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => MessageDetailScreen(message: m, showStatus: true)),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${tr('to')}: ${m.inmateName}',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: brandMid)),
                    const SizedBox(height: 4),
                    Text(m.text, maxLines: 4, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, height: 1.5, color: inkColor)),
                  ]),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Row(mainAxisSize: MainAxisSize.min, children: [
              Text(formatDate(m.createdAt), style: const TextStyle(fontSize: 11, color: mutedInk)),
              const SizedBox(width: 8),
              StatusChip(m.status),
            ]),
            if (rejected)
              Container(
                margin: const EdgeInsets.only(top: 6),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF1F1),
                  border: Border.all(color: const Color(0xFFF5C2C2)),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text('${tr('remark')}: ${m.adminRemark}',
                    style: const TextStyle(fontSize: 13, height: 1.45, color: Color(0xFF7F1D1D))),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Write a new message to an inmate.
class ComposeScreen extends StatefulWidget {
  final AppUser user;
  final Inmate? preselected;
  const ComposeScreen({super.key, required this.user, this.preselected});
  @override
  State<ComposeScreen> createState() => _ComposeScreenState();
}

class _ComposeScreenState extends State<ComposeScreen> {
  final _text = TextEditingController();
  Inmate? _inmate;
  Uint8List? _image;
  String? _imageMime;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _inmate = widget.preselected;
  }

  Future<void> _pickImage() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 80);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (bytes.length > 5 * 1024 * 1024) {
      if (mounted) showSnack(context, tr('image_too_big'));
      return;
    }
    final mime = file.mimeType ??
        (file.name.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg');
    setState(() {
      _image = bytes;
      _imageMime = mime;
    });
  }

  Future<void> _send() async {
    if (_inmate == null || _text.text.trim().isEmpty) {
      showSnack(context, '${tr('select_inmate')} / ${tr('message')}: ${tr('required')}');
      return;
    }
    setState(() => _busy = true);
    try {
      await AppService.instance.sendMessage(
        sender: widget.user,
        inmate: _inmate!,
        text: _text.text,
        imageBytes: _image,
        imageMime: _imageMime,
      );
      if (!mounted) return;
      showSnack(context, tr('sent_ok'));
      Navigator.pop(context);
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('write_message'))),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          StreamBuilder<List<Inmate>>(
            stream: AppService.instance.watchMyInmates(widget.user.email),
            builder: (context, snap) {
              final list = snap.data ?? [];
              if (snap.hasData && list.isEmpty) return Text(tr('no_inmates'));
              final selectedId = list.any((i) => i.id == _inmate?.id) ? _inmate!.id : null;
              return DropdownButtonFormField<String>(
                initialValue: selectedId,
                decoration: InputDecoration(labelText: tr('select_inmate')),
                items: [
                  for (final i in list)
                    DropdownMenuItem(value: i.id, child: Text('${i.name} (${i.inmateNumber})')),
                ],
                onChanged: (id) => setState(() => _inmate = list.firstWhere((i) => i.id == id)),
              );
            },
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: brandMint, borderRadius: BorderRadius.circular(14)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.shield_outlined, color: brandColor, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: '${tr('guidelines_title')}: ', style: const TextStyle(fontWeight: FontWeight.w700)),
                  TextSpan(text: tr('guidelines_body')),
                ]), style: const TextStyle(fontSize: 13, height: 1.5, color: brandColor)),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _text,
            maxLines: 8,
            maxLength: 2000,
            decoration: InputDecoration(labelText: tr('message'), hintText: tr('message_hint'), alignLabelWithHint: true),
          ),
          const SizedBox(height: 8),
          if (_image != null) ...[
            ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.memory(_image!, height: 180, fit: BoxFit.cover)),
            TextButton.icon(
              onPressed: () => setState(() => _image = null),
              icon: const Icon(Icons.delete_outline),
              label: Text(tr('remove_image')),
            ),
          ] else
            OutlinedButton.icon(
              onPressed: _pickImage,
              icon: const Icon(Icons.image_outlined),
              label: Text(tr('attach_image')),
            ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _busy ? null : _send,
            icon: _busy
                ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.send),
            label: Text(tr('send')),
          ),
        ]),
      ),
    );
  }
}

/// Shows one message. Used by both family (with status) and inmate.
class MessageDetailScreen extends StatelessWidget {
  final Message message;
  final bool showStatus;
  const MessageDetailScreen({super.key, required this.message, this.showStatus = false});

  @override
  Widget build(BuildContext context) {
    final m = message;
    return Scaffold(
      appBar: AppBar(title: Text(tr('message'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (showStatus) ...[
          Row(children: [Text('${tr('status')}: '), StatusChip(m.status)]),
          const SizedBox(height: 12),
        ],
        Text(showStatus ? '${tr('to')}: ${m.inmateName}' : '${tr('from')}: ${m.senderName}',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        Text('${tr('sent_on')}: ${formatDate(m.createdAt)}', style: const TextStyle(color: mutedInk)),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
          child: SelectableText(m.text, style: const TextStyle(fontSize: 17, height: 1.6)),
        ),
        if (m.imageUrl != null) ...[
          const SizedBox(height: 16),
          ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.network(m.imageUrl!)),
        ],
        if (showStatus && (m.adminRemark ?? '').isNotEmpty) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: m.status == 'rejected' ? const Color(0xFFFFF1F1) : brandMint,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('remark'), style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(m.adminRemark!, style: const TextStyle(height: 1.5)),
            ]),
          ),
        ],
      ]),
    );
  }
}

class ProfileTab extends StatefulWidget {
  final AppUser user;
  const ProfileTab({super.key, required this.user});
  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<ProfileTab> {
  late final _name = TextEditingController(text: widget.user.name);
  late final _phone = TextEditingController(text: widget.user.phone);

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.all(16), children: [
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
        child: Row(children: [
          InitialsAvatar(widget.user.name),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.user.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              Text(widget.user.email, style: const TextStyle(color: mutedInk)),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 8),
      if (widget.user.cnic.isNotEmpty)
        ListTile(leading: const Icon(Icons.badge_outlined), title: Text(widget.user.cnic)),
      const SizedBox(height: 8),
      TextField(controller: _name, decoration: InputDecoration(labelText: tr('name'))),
      const SizedBox(height: 12),
      TextField(controller: _phone, decoration: InputDecoration(labelText: tr('phone'))),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: () async {
          try {
            await AppService.instance.updateProfile(widget.user.uid, name: _name.text, phone: _phone.text);
            if (context.mounted) showSnack(context, tr('saved'));
          } catch (e) {
            if (context.mounted) showSnack(context, friendlyError(e));
          }
        },
        child: Text(tr('save')),
      ),
      const SizedBox(height: 24),
      OutlinedButton.icon(
        onPressed: AppService.instance.logout,
        icon: const Icon(Icons.logout),
        label: Text(tr('logout')),
      ),
    ]);
  }
}
