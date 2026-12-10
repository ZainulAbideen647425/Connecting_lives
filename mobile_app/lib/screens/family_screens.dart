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
    return StreamBuilder<List<Inmate>>(
      stream: AppService.instance.watchMyInmates(user.email),
      builder: (context, snap) {
        if (snap.hasError) return Center(child: Text(friendlyError(snap.error!)));
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final list = snap.data!;
        if (list.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(tr('no_inmates'), textAlign: TextAlign.center),
            ),
          );
        }
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            for (final i in list)
              Card(
                child: ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.person)),
                  title: Text(i.name),
                  subtitle: Text('${i.inmateNumber} · ${tr('jail')}: ${i.jail} ${i.block}'),
                  trailing: const Icon(Icons.edit_note),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => ComposeScreen(user: user, preselected: i)),
                  ),
                ),
              ),
          ],
        );
      },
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
            return Card(
              child: ListTile(
                title: Text('${tr('to')}: ${m.inmateName}'),
                subtitle: Text(m.text, maxLines: 2, overflow: TextOverflow.ellipsis),
                trailing: StatusChip(m.status),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => MessageDetailScreen(message: m, showStatus: true)),
                ),
              ),
            );
          },
        );
      },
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
        if (showStatus) Row(children: [Text('${tr('status')}: '), StatusChip(m.status)]),
        Text(showStatus ? '${tr('to')}: ${m.inmateName}' : '${tr('from')}: ${m.senderName}',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        Text('${tr('sent_on')}: ${formatDate(m.createdAt)}', style: const TextStyle(color: Colors.grey)),
        const Divider(height: 24),
        SelectableText(m.text, style: const TextStyle(fontSize: 17, height: 1.5)),
        if (m.imageUrl != null) ...[
          const SizedBox(height: 16),
          ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.network(m.imageUrl!)),
        ],
        if (showStatus && (m.adminRemark ?? '').isNotEmpty) ...[
          const SizedBox(height: 16),
          Card(
            color: Colors.amber.shade50,
            child: ListTile(title: Text(tr('remark')), subtitle: Text(m.adminRemark!)),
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
      ListTile(leading: const Icon(Icons.email_outlined), title: Text(widget.user.email)),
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
