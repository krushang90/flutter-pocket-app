import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/navigation/pocket_back.dart';
import '../../../core/network/api_exception_mapper.dart';
import '../../../core/profile/member_profile.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/validation/field_validators.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../../core/widgets/pocket_notice.dart';
import '../../home/data/pocket_member_repository.dart';
import '../../home/presentation/member_data_controller.dart';

class MyVoiceScreen extends ConsumerStatefulWidget {
  const MyVoiceScreen({super.key});

  @override
  ConsumerState<MyVoiceScreen> createState() => _MyVoiceScreenState();
}

class _MyVoiceScreenState extends ConsumerState<MyVoiceScreen> {
  String? _topic;
  String? _topicCode;
  List<Map<String, dynamic>> _topics = const [];
  final _message = TextEditingController();
  String? _screenshotName;
  var _includeInfo = true;
  var _busy = false;
  var _showErrors = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadTopics();
  }

  Future<void> _loadTopics() async {
    try {
      final rows =
          await ref.read(pocketMemberRepositoryProvider).catalogApi.fetchVoiceTopics();
      final active = [
        for (final row in rows)
          if (row['active'] != false) row,
      ];
      if (!mounted) return;
      setState(() {
        _topics = active;
        if (_topic == null && active.isNotEmpty) {
          _topic = '${active.first['title'] ?? active.first['code']}';
          _topicCode = '${active.first['code'] ?? _topic}';
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = memberFacingError(e));
    }
  }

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
    if (_topic == null || messageError(message) != null) {
      setState(() => _showErrors = true);
      scrollToFirstError(context);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(pocketMemberRepositoryProvider).memberApi.postVoice({
        'topic_code': _topicCode ?? _topic,
        'message': message,
        if (_screenshotName != null) 'screenshot_path': _screenshotName,
        if (_includeInfo) 'app_version': '0.1.2',
      });
      if (!mounted) return;
      context.go('/app/my-voice-sent');
    } catch (e) {
      if (mounted) {
        final text = memberFacingError(e, 'Could not send. Try again.');
        setState(() => _error = text);
        showPocketNotice(context, text, error: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvasGrey,
      body: SafeArea(
        child: Column(
          children: [
            PocketNavHeader(
              title: 'My Voice',
              onBack: () => pocketBack(context, fallback: '/app/help'),
            ),
            Expanded(
              // Not a lazy list: an error above the button must exist to scroll to.
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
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
                    if (_topics.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 12),
                        child: Text(
                          'Topics load from Pocket. Retry if this stays empty.',
                          style: TextStyle(color: AppColors.muted),
                        ),
                      ),
                    for (final topic in _topics)
                      InkWell(
                        onTap: () => setState(() {
                          _topic = '${topic['title'] ?? topic['code']}';
                          _topicCode = '${topic['code'] ?? _topic}';
                        }),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          child: Row(
                            children: [
                              Icon(
                                _topic == '${topic['title'] ?? topic['code']}'
                                    ? Icons.radio_button_checked
                                    : Icons.radio_button_unchecked,
                                color: _topic == '${topic['title'] ?? topic['code']}'
                                    ? AppColors.orange
                                    : AppColors.muted,
                                size: 22,
                              ),
                              const SizedBox(width: 12),
                              Text(
                                '${topic['title'] ?? topic['code']}',
                                style: const TextStyle(
                                  color: AppColors.navy,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    PocketFieldError(
                      _showErrors && _topic == null ? 'Pick a topic.' : null,
                    ),
                    const PocketFieldLabel('Your message'),
                    PocketTextField(
                      controller: _message,
                      errorText:
                          _showErrors ? messageError(_message.text) : null,
                      textCapitalization: TextCapitalization.sentences,
                      hint: () {
                        for (final topic in _topics) {
                          if ('${topic['title'] ?? topic['code']}' == _topic) {
                            final hint = '${topic['hint'] ?? ''}'.trim();
                            if (hint.isNotEmpty) return hint;
                          }
                        }
                        return 'Describe the issue';
                      }(),
                      maxLines: 4,
                      maxLength: maxMessageLength,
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
  String _topic = 'Your message';

  @override
  void initState() {
    super.initState();
    ref.read(pocketMemberRepositoryProvider).memberApi.fetchVoice().then((data) {
      final items = data['items'];
      if (items is! List || items.isEmpty || !mounted) return;
      final last = items.first;
      if (last is! Map) return;
      final topic = last['my_voice_topics'];
      final title = topic is Map ? topic['title'] : last['topic'];
      if (title != null) setState(() => _topic = '$title');
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(memberDashboardProvider).value?.profile ?? {};
    final full = memberDisplayName(profile, fallback: 'there');
    final first = full.isEmpty ? 'there' : full.split(RegExp(r'\s+')).first;
    return Scaffold(
      backgroundColor: AppColors.canvasGrey,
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
                      'We receive your topic, message, screenshot and app version so we can reply.',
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
