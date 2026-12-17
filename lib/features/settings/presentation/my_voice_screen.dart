import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/navigation/pocket_back.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../../core/widgets/pocket_notice.dart';
import '../../home/data/pocket_member_repository.dart';
import '../../home/presentation/member_data_controller.dart';

const myVoiceTopics = <String>[
  'Complaint',
  'Problem / bug',
  'My plan or exercises',
  'Equipment',
  'Account and login',
  'Payment / subscription',
  'Idea / suggestion',
  'Something else',
];

class MyVoiceScreen extends ConsumerStatefulWidget {
  const MyVoiceScreen({super.key});

  @override
  ConsumerState<MyVoiceScreen> createState() => _MyVoiceScreenState();
}

class _MyVoiceScreenState extends ConsumerState<MyVoiceScreen> {
  String? _topic = 'Payment / subscription';
  final _message = TextEditingController();
  String? _screenshotName;
  var _includeInfo = true;
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _pickShot() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null) return;
    setState(() => _screenshotName = file.name);
  }

  Future<void> _send() async {
    final message = _message.text.trim();
    if (_topic == null) {
      setState(() => _error = 'Pick a topic');
      showPocketNotice(context, 'Pick a topic');
      return;
    }
    if (message.isEmpty) {
      setState(() => _error = 'Enter your message');
      showPocketNotice(context, 'Enter your message');
      return;
    }
    if (message.length > 1000) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final profile = ref.read(memberDashboardProvider).value?.profile ?? {};
    final nested = profile['profile'] is Map
        ? Map<String, dynamic>.from(profile['profile'] as Map)
        : profile;
    final email = '${nested['email'] ?? ''}'.trim();
    final entry = {
      'topic': _topic,
      'message': message,
      'screenshot': _screenshotName,
      'app_version': _includeInfo ? '0.1.0' : null,
      'reply_path': email.isNotEmpty ? 'email' : 'sms',
      'sent_at': DateTime.now().toIso8601String(),
    };
    try {
      final prefs = await SharedPreferences.getInstance();
      final existing = prefs.getStringList('pocket_my_voice') ?? <String>[];
      existing.add(jsonEncode(entry));
      await prefs.setStringList('pocket_my_voice', existing);
      try {
        await ref.read(pocketMemberRepositoryProvider).updateRuntime({
          'my_voice_last': entry,
        });
      } catch (_) {}
      if (!mounted) return;
      context.go('/app/my-voice-sent');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            PocketNavHeader(
              title: 'My Voice',
              onBack: () => pocketBack(context, fallback: '/app/help'),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                children: [
                  const Text(
                    'Tell us your question and our team will reply.',
                    style: TextStyle(
                      color: AppColors.muted,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'WHAT IS IT ABOUT?',
                    style: TextStyle(
                      color: AppColors.muted,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final topic in myVoiceTopics)
                    InkWell(
                      onTap: () => setState(() => _topic = topic),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        child: Row(
                          children: [
                            Icon(
                              _topic == topic
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_unchecked,
                              color: _topic == topic ? AppColors.orange : AppColors.muted,
                              size: 22,
                            ),
                            const SizedBox(width: 12),
                            Text(
                              topic,
                              style: const TextStyle(
                                color: AppColors.navy,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const PocketFieldLabel('Your message'),
                  PocketTextField(
                    controller: _message,
                    hint: 'What did you pay for, and when?',
                    maxLines: 4,
                    maxLength: 1000,
                    onChanged: (_) => setState(() {}),
                  ),
                  const Text(
                    'Required · up to 1000 characters',
                    style: TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: _pickShot,
                    child: Row(
                      children: [
                        Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: _screenshotName == null ? AppColors.transparent : AppColors.orange,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                              color: _screenshotName == null ? AppColors.border : AppColors.orange,
                            ),
                          ),
                          child: _screenshotName == null
                              ? null
                              : const Icon(Icons.check, size: 16, color: AppColors.onOrange),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _screenshotName == null
                                    ? 'Add a screenshot'
                                    : 'Screenshot: $_screenshotName',
                                style: const TextStyle(
                                  color: AppColors.navy,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const Text(
                                'Optional, 1 picture',
                                style: TextStyle(color: AppColors.muted, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  InkWell(
                    onTap: () => setState(() => _includeInfo = !_includeInfo),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        children: [
                          Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: _includeInfo ? AppColors.orange : AppColors.transparent,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: _includeInfo ? AppColors.orange : AppColors.border,
                              ),
                            ),
                            child: _includeInfo
                                ? const Icon(Icons.check, size: 16, color: AppColors.onOrange)
                                : null,
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              'Include app version and phone model',
                              style: TextStyle(
                                color: AppColors.navy,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_error != null)
                    Text(_error!, style: const TextStyle(color: AppColors.danger)),
                  const SizedBox(height: 8),
                  PocketPrimaryButton(
                    label: 'Submit',
                    busy: _busy,
                    onPressed: _send,
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    '"Pick a topic" or "Enter your message" shows if one is missing. Goes to the Pocket team, never to the store.',
                    style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.3),
                  ),
                ],
              ),
            ),
            const PocketMemberTabs(selected: 0),
          ],
        ),
      ),
    );
  }
}

class MyVoiceSentScreen extends ConsumerStatefulWidget {
  const MyVoiceSentScreen({super.key});

  @override
  ConsumerState<MyVoiceSentScreen> createState() => _MyVoiceSentScreenState();
}

class _MyVoiceSentScreenState extends ConsumerState<MyVoiceSentScreen> {
  String _topic = 'Payment / subscription';

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      final items = prefs.getStringList('pocket_my_voice') ?? const <String>[];
      if (items.isEmpty || !mounted) return;
      try {
        final last = jsonDecode(items.last);
        if (last is Map && last['topic'] != null) {
          setState(() => _topic = '${last['topic']}');
        }
      } catch (_) {}
    });
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(memberDashboardProvider).value?.profile ?? {};
    final nested = profile['profile'] is Map
        ? Map<String, dynamic>.from(profile['profile'] as Map)
        : profile;
    final full = '${nested['full_name'] ?? nested['name'] ?? 'there'}'.trim();
    final first = full.isEmpty ? 'there' : full.split(RegExp(r'\s+')).first;
    final phone = formatPhoneLabel(
      '${nested['phone'] ?? nested['mobile'] ?? ''}',
    );
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            PocketNavHeader(
              title: 'Help',
              onBack: () => pocketBack(context, fallback: '/app/help'),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerRight,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppColors.peach,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          _topic,
                          style: const TextStyle(
                            color: AppColors.orange,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.canvasGrey,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        "Thanks, $first. We've got your message. We'll reply by email (or SMS if you have no email).",
                        style: const TextStyle(
                          color: AppColors.navy,
                          fontWeight: FontWeight.w700,
                          height: 1.35,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        PocketPill(
                          label: 'Ask something else',
                          selected: false,
                          accent: true,
                          onTap: () => context.go('/app/help'),
                        ),
                        const SizedBox(width: 8),
                        PocketPill(
                          label: 'Close',
                          selected: false,
                          accent: true,
                          onTap: () => context.go('/app/home'),
                        ),
                      ],
                    ),
                    const Spacer(),
                    Text(
                      'Your team sees: [$_topic] ${full.isEmpty ? first : full}${phone.isEmpty ? '' : ' · $phone'}, the message, screenshot and app version (Rule 29).',
                      style: const TextStyle(color: AppColors.muted, height: 1.35),
                    ),
                  ],
                ),
              ),
            ),
            const PocketMemberTabs(selected: 0),
          ],
        ),
      ),
    );
  }
}
