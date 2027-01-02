import '../privacy/privacy.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/services/demo_backend.dart';
import '../../core/services/handles.dart';

String keyFor(String uid) => 'profile.links.$uid';
Future<Map<String, String>> profileLinks(String uid) async {
  final prefs = await SharedPreferences.getInstance();
  try {
    return checkedHandles(
      jsonDecode(prefs.getString(keyFor(uid)) ?? '{}') as Map,
    );
  } catch (_) {
    return {};
  }
}

Future<void> clearProfile(String uid) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.remove(keyFor(uid));
  await prefs.remove(DemoBackend.eventKey(uid));
}

Future<Map<String, String>?> editProfileLinks(
  BuildContext context,
  Map<String, String> links,
  bool en,
) => showModalBottomSheet<Map<String, String>>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _Editor(links, en),
);

Future<bool> saveProfileLinks(String uid, Map<String, String> links) async {
  final prefs = await SharedPreferences.getInstance();
  return prefs.setString(keyFor(uid), jsonEncode(checkedHandles(links)));
}

class SocialLinks extends StatefulWidget {
  const SocialLinks({super.key, required this.uid});
  final String uid;
  @override
  State<SocialLinks> createState() => _SocialLinksState();
}

class _SocialLinksState extends State<SocialLinks> {
  late Future<Map<String, String>> saved = profileLinks(widget.uid);
  bool get en => DemoBackend.instance.language == 'en';
  Future<void> edit(Map<String, String> values) async {
    final result = await editProfileLinks(context, values, en);
    if (result == null || !mounted) return;
    final ok = await saveProfileLinks(widget.uid, result);
    if (!mounted) return;
    if (ok) {
      setState(() {
        saved = Future.value(result);
      });
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(en ? 'Could not save' : 'Kaydedilemedi')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, String>>(
    future: saved,
    builder: (context, snap) {
      final links = snap.data ?? {};
      return Card(
        child: Column(
          children: [
            ListTile(
              leading: const Icon(Icons.alternate_email),
              title: Text(en ? 'Social accounts' : 'Sosyal hesaplar'),
              subtitle: Text(
                en
                    ? 'Optional · confirm before sharing in each live room'
                    : 'İsteğe bağlı · her canlı odada paylaşmadan önce onayla',
              ),
              trailing: const Icon(Icons.edit_outlined),
              onTap: snap.hasData ? () => edit(links) : null,
            ),
            LinkList(links),
          ],
        ),
      );
    },
  );
}

class LinkList extends StatelessWidget {
  const LinkList(this.links, {super.key});
  final Map<String, String> links;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final entry in links.entries)
        ListTile(
          title: Text(entry.key),
          subtitle: Text('@${entry.value}'),
          trailing: const Icon(Icons.copy_rounded),
          onTap: () async {
            await Clipboard.setData(
              ClipboardData(text: '${platforms[entry.key]}${entry.value}'),
            );
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    DemoBackend.instance.language == 'en'
                        ? 'Link copied'
                        : 'Bağlantı kopyalandı',
                  ),
                ),
              );
            }
          },
        ),
    ],
  );
}

class _Editor extends StatefulWidget {
  const _Editor(this.values, this.en);
  final Map<String, String> values;
  final bool en;
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  final form = GlobalKey<FormState>();
  late final values = Map<String, String>.of(widget.values);
  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        22,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Form(
        key: form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.en
                  ? 'Handles are saved on this device. Clear a field to remove it.'
                  : 'Kullanıcı adların bu cihazda saklanır. Kaldırmak için alanı boş bırak.',
            ),
            PrivacyLink(en: widget.en),
            for (final network in platforms.keys)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: TextFormField(
                  initialValue: values[network],
                  autocorrect: false,
                  decoration: InputDecoration(
                    labelText: network,
                    prefixText: '@',
                  ),
                  validator: (v) {
                    try {
                      checkedHandles({network: v});
                      return null;
                    } catch (_) {
                      return widget.en
                          ? 'Check handle'
                          : 'Kullanıcı adını kontrol et';
                    }
                  },
                  onChanged: (v) => values[network] = v,
                ),
              ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                if (form.currentState!.validate()) {
                  Navigator.pop(context, checkedHandles(values));
                }
              },
              child: Text(widget.en ? 'Save' : 'Kaydet'),
            ),
          ],
        ),
      ),
    ),
  );
}
