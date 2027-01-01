import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/navigation/pocket_back.dart';
import '../../../core/profile/height_units.dart';
import '../../../core/profile/member_profile.dart';
import '../../../core/network/api_exception_mapper.dart';
import '../../../core/notifications/phone_notifications.dart';
import '../../../core/notifications/workout_reminders.dart';
import '../../../core/storage/pocket_ui_store.dart';
import '../../address/data/places_provider.dart';
import '../../address/presentation/place_fields.dart';
import '../../auth/domain/auth_models.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/validation/field_validators.dart';
import '../../../core/validation/input_formatters.dart';
import '../../../core/widgets/pocket_canvas.dart';
import '../../../core/widgets/pocket_notice.dart';
import '../../home/data/pocket_member_repository.dart';
import '../../home/domain/plan_calendar.dart';
import '../../home/presentation/member_data_controller.dart';
import '../../home/presentation/notifications_screen.dart';
import '../../plan_setup/data/final9_prefs_store.dart';
import '../../workout/domain/exercise_view.dart';
import '../../workout/presentation/exercise_thumb.dart';
import '../../workout/presentation/favourite_actions.dart';
import 'settings_screen.dart';

void _showSaveError(BuildContext context, Object error) {
  showPocketNotice(
    context,
    memberFacingError(error, 'Could not save. Try again.'),
    error: true,
  );
}

class _SettingsScaffold extends StatelessWidget {
  const _SettingsScaffold({
    required this.title,
    required this.child,
    this.action,
  });

  final String title;
  final Widget child;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvasGrey,
      body: SafeArea(
        child: Column(
          children: [
            PocketNavHeader(
              title: title,
              onBack: () => pocketBack(context, fallback: '/app/settings'),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                children: [child],
              ),
            ),
            if (action != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: action,
              ),
            const PocketMemberTabs(selected: 3),
          ],
        ),
      ),
    );
  }
}

class NameEditScreen extends ConsumerStatefulWidget {
  const NameEditScreen({super.key});

  @override
  ConsumerState<NameEditScreen> createState() => _NameEditScreenState();
}

class _NameEditScreenState extends ConsumerState<NameEditScreen> {
  late final TextEditingController _name;
  var _busy = false;
  var _showError = false;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(memberDashboardProvider).value?.profile ?? {};
    final nested = memberProfileMap(profile);
    _name = TextEditingController(text: '${nested['display_name'] ?? nested['full_name'] ?? nested['name'] ?? ''}');
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _SettingsScaffold(
      title: 'Name',
      action: PocketPrimaryButton(
        label: 'Save',
        busy: _busy,
        onPressed: () async {
          final name = _name.text.trim();
          if (nameError(name) != null) {
            setState(() => _showError = true);
            scrollToFirstError(context);
            return;
          }
          setState(() => _busy = true);
          try {
            await ref.read(pocketMemberRepositoryProvider).updateProfile({
              'full_name': name,
            });
            await ref.read(memberDashboardProvider.notifier).refresh();
            if (context.mounted) context.pop();
          } catch (e) {
            if (context.mounted) _showSaveError(context, e);
          } finally {
            if (mounted) setState(() => _busy = false);
          }
        },
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PocketFieldLabel('Full name'),
          PocketTextField(
            controller: _name,
            hint: 'Rahul Sharma',
            errorText: _showError ? nameError(_name.text) : null,
            keyboardType: TextInputType.name,
            textCapitalization: TextCapitalization.words,
            autofillHints: const [AutofillHints.name],
            inputFormatters: nameInputFormatters,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          const Text(
            "Edit any time · can't be empty",
            style: TextStyle(color: AppColors.muted, height: 1.35),
          ),
        ],
      ),
    );
  }
}

class AddressEditScreen extends ConsumerStatefulWidget {
  const AddressEditScreen({super.key});

  @override
  ConsumerState<AddressEditScreen> createState() => _AddressEditScreenState();
}

class _AddressEditScreenState extends ConsumerState<AddressEditScreen> {
  late final TextEditingController _house;
  late final TextEditingController _area;
  late final TextEditingController _pin;
  var _country = 'India';
  var _state = '';
  var _city = '';
  var _busy = false;
  var _showErrors = false;

  Map<AddressField, String> get _errors => addressFormErrors(
        house: _house.text,
        area: _area.text,
        country: _country,
        state: _state,
        city: _city,
        postal: _pin.text,
      );

  Map<String, dynamic> _nested() {
    final profile = ref.read(memberDashboardProvider).value?.profile ?? {};
    return memberProfileMap(profile);
  }

  @override
  void initState() {
    super.initState();
    final parsed = _parse();
    _house = TextEditingController(text: parsed.building);
    _area = TextEditingController(text: parsed.area);
    _pin = TextEditingController(text: parsed.postalCode);
    _country = parsed.country;
    _state = parsed.state;
    _city = parsed.city;
    if (_state.isEmpty) _findState(parsed);
  }

  ParsedAddress _parse({Iterable<String> knownStates = const []}) {
    final nested = _nested();
    final address = nested['address'] is Map
        ? Map<String, dynamic>.from(nested['address'] as Map)
        : const <String, dynamic>{};
    return parseSavedAddress(
      building: '${address['building'] ?? nested['building_name'] ?? ''}',
      area: '${address['area'] ?? nested['area'] ?? ''}',
      city: '${nested['city'] ?? address['city'] ?? nested['address_line'] ?? ''}',
      postalCode: '${address['pin'] ?? nested['postal_code'] ?? ''}',
      state: '${address['state'] ?? nested['state'] ?? ''}',
      country: '${nested['address_country'] ?? nested['country'] ?? 'India'}',
      knownStates: knownStates,
    );
  }

  /// Older addresses can hold the state before the PIN code. Read them again
  /// with the state list, unless the member has already started editing.
  Future<void> _findState(ParsedAddress first) async {
    final places = await ref.read(placesProvider(first.country).future);
    if (!mounted) return;
    final untouched = _state.isEmpty &&
        _city == first.city &&
        _country == first.country &&
        _house.text == first.building &&
        _area.text == first.area;
    final parsed = _parse(knownStates: places.keys);
    if (!untouched || parsed.state.isEmpty) return;
    setState(() {
      _house.text = parsed.building;
      _area.text = parsed.area;
      _state = parsed.state;
      _city = parsed.city;
    });
  }

  @override
  void dispose() {
    _house.dispose();
    _area.dispose();
    _pin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final errors = _showErrors ? _errors : const <AddressField, String>{};
    return _SettingsScaffold(
      title: 'Address',
      action: PocketPrimaryButton(
        label: 'Save',
        busy: _busy,
        onPressed: () async {
          if (_errors.isNotEmpty) {
            setState(() => _showErrors = true);
            scrollToFirstError(context);
            return;
          }
          setState(() => _busy = true);
          try {
            await ref.read(pocketMemberRepositoryProvider).updateProfile({
              'address_line': joinAddressLine(
                buildingName: _house.text,
                area: _area.text,
                city: _city,
                postalCode: _pin.text,
                state: _state,
                country: _country,
              ),
              'address_country': _country,
              'country': _country,
            });
            await ref.read(memberDashboardProvider.notifier).refresh();
            if (context.mounted) context.pop();
          } catch (e) {
            if (context.mounted) _showSaveError(context, e);
          } finally {
            if (mounted) setState(() => _busy = false);
          }
        },
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Where do you live?',
            style: TextStyle(
              color: AppColors.navy,
              fontSize: 26,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Full address is required.',
            style: TextStyle(color: AppColors.muted),
          ),
          const SizedBox(height: 14),
          const PocketFieldLabel('House / flat, street'),
          PocketTextField(
            controller: _house,
            hint: '12, MG Road',
            errorText: errors[AddressField.house],
            textCapitalization: TextCapitalization.words,
            inputFormatters: houseInputFormatters,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          const PocketFieldLabel('Area'),
          PocketTextField(
            controller: _area,
            hint: 'Shivajinagar',
            errorText: errors[AddressField.area],
            textCapitalization: TextCapitalization.words,
            inputFormatters: areaInputFormatters,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          PlaceFields(
            country: _country,
            state: _state,
            city: _city,
            errors: errors,
            onChanged: (place) => setState(() {
              _country = place.country;
              _state = place.state;
              _city = place.city;
            }),
          ),
          const SizedBox(height: 12),
          PocketFieldLabel(postalLabel(_country)),
          PocketTextField(
            controller: _pin,
            hint: isIndia(_country) ? '411005' : null,
            errorText: errors[AddressField.postal],
            keyboardType: postalDigits(_country) == null
                ? TextInputType.text
                : TextInputType.number,
            textCapitalization: TextCapitalization.characters,
            inputFormatters: postalInputFormatters(_country),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
    );
  }
}

class ChangeMobileScreen extends ConsumerStatefulWidget {
  const ChangeMobileScreen({super.key});

  @override
  ConsumerState<ChangeMobileScreen> createState() => _ChangeMobileScreenState();
}

class _ChangeMobileScreenState extends ConsumerState<ChangeMobileScreen> {
  final _phone = TextEditingController();
  var _code = '';
  var _busy = false;
  var _showErrors = false;

  /// Number the OTP went to. A different number needs a new OTP.
  String? _sentTo;

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  String? get _phoneError {
    final nested =
        memberProfileMap(ref.read(memberDashboardProvider).value?.profile ?? {});
    final current =
        nested['phone'] ?? nested['mobile'] ?? ref.read(authControllerProvider).phone;
    return newPhoneError(_phone.text, current: '${current ?? ''}');
  }

  void _phoneChanged() {
    setState(() {
      if (_sentTo == null || _sentTo == digitsOf(_phone.text)) return;
      _sentTo = null;
      _code = '';
      _showErrors = false;
    });
  }

  Future<void> _submit() async {
    final sent = _sentTo != null;
    if (_phoneError != null || (sent && otpError(_code) != null)) {
      setState(() => _showErrors = true);
      scrollToFirstError(context);
      return;
    }
    final phone = digitsOf(_phone.text);
    final api = ref.read(pocketMemberRepositoryProvider).memberApi;
    setState(() {
      _busy = true;
      _showErrors = false;
    });
    try {
      if (!sent) {
        await api.requestPhoneChange(phone);
        if (mounted && digitsOf(_phone.text) == phone) {
          setState(() => _sentTo = phone);
        }
        return;
      }
      await api.verifyPhoneChange(phone: phone, code: _code);
      await ref.read(memberDashboardProvider.notifier).refresh();
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) _showSaveError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sent = _sentTo != null;
    return _SettingsScaffold(
      title: 'Change mobile',
      action: PocketPrimaryButton(
        label: sent ? 'Verify and save' : 'Send OTP',
        busy: _busy,
        onPressed: _submit,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PocketFieldLabel('New mobile number'),
          PocketTextField(
            controller: _phone,
            hint: '98765 11111',
            errorText: _showErrors ? _phoneError : null,
            keyboardType: TextInputType.phone,
            inputFormatters: const [PhoneInputFormatter(spaced: true)],
            onChanged: (_) => _phoneChanged(),
          ),
          const SizedBox(height: 8),
          const Text(
            "We'll send an OTP to the new number. After it's verified, only the new number logs in.",
            style: TextStyle(color: AppColors.muted, height: 1.35),
          ),
          if (sent) ...[
            const SizedBox(height: 16),
            PocketOtpBoxes(
              errorText: _showErrors ? otpError(_code) : null,
              onChanged: (value) => setState(() => _code = value),
            ),
          ],
        ],
      ),
    );
  }
}

class EmailEditScreen extends ConsumerStatefulWidget {
  const EmailEditScreen({super.key});

  @override
  ConsumerState<EmailEditScreen> createState() => _EmailEditScreenState();
}

class _EmailEditScreenState extends ConsumerState<EmailEditScreen> {
  late final TextEditingController _email;
  var _busy = false;
  var _code = '';
  var _showErrors = false;

  /// Email the code went to. A different email needs a new code.
  String? _sentTo;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(memberDashboardProvider).value?.profile ?? {};
    final nested = memberProfileMap(profile);
    final email = '${nested['email'] ?? ''}'.trim();
    _email = TextEditingController(text: email);
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  void _emailChanged() {
    setState(() {
      if (_sentTo == null || _sentTo == _email.text.trim()) return;
      _sentTo = null;
      _code = '';
      _showErrors = false;
    });
  }

  Future<void> _submit() async {
    final sent = _sentTo != null;
    final email = _email.text.trim();
    if (emailError(email) != null || (sent && otpError(_code) != null)) {
      setState(() => _showErrors = true);
      scrollToFirstError(context);
      return;
    }
    final api = ref.read(pocketMemberRepositoryProvider).memberApi;
    setState(() {
      _busy = true;
      _showErrors = false;
    });
    try {
      if (!sent) {
        await api.requestEmailChange(email);
        if (mounted && _email.text.trim() == email) {
          setState(() => _sentTo = email);
        }
        return;
      }
      await api.verifyEmailChange(email: email, code: _code);
      await ref.read(memberDashboardProvider.notifier).refresh();
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) _showSaveError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sent = _sentTo != null;
    return _SettingsScaffold(
      title: 'Email',
      action: PocketPrimaryButton(
        label: sent ? 'Verify and save' : 'Send verification',
        busy: _busy,
        onPressed: _submit,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.peach,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Add an email to keep your account safe',
                  style: TextStyle(color: AppColors.navy, fontWeight: FontWeight.w800),
                ),
                SizedBox(height: 4),
                Text(
                  'No email yet: this card shows on your Profile. It never blocks a workout.',
                  style: TextStyle(color: AppColors.muted, height: 1.35),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const PocketFieldLabel('Email'),
          PocketTextField(
            controller: _email,
            hint: 'you@email.com',
            errorText: _showErrors ? emailError(_email.text) : null,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            inputFormatters: emailInputFormatters,
            onChanged: (_) => _emailChanged(),
          ),
          const SizedBox(height: 8),
          const Text(
            "We'll send a code or link. The new email is saved only once it's verified; until then your old one stays.",
            style: TextStyle(color: AppColors.muted, height: 1.35),
          ),
          if (sent) ...[
            const SizedBox(height: 16),
            PocketOtpBoxes(
              errorText: _showErrors ? otpError(_code) : null,
              onChanged: (value) => setState(() => _code = value),
            ),
          ],
        ],
      ),
    );
  }
}

class DobEditScreen extends ConsumerStatefulWidget {
  const DobEditScreen({super.key});

  @override
  ConsumerState<DobEditScreen> createState() => _DobEditScreenState();
}

class _DobEditScreenState extends ConsumerState<DobEditScreen> {
  var _iso = '';
  var _busy = false;
  var _showError = false;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(memberDashboardProvider).value?.profile ?? {};
    final nested = memberProfileMap(profile);
    final raw = '${nested['date_of_birth'] ?? nested['dob'] ?? ''}';
    _iso = parseDobInput(raw) ?? raw;
  }

  @override
  Widget build(BuildContext context) {
    return _SettingsScaffold(
      title: 'Date of birth',
      action: PocketPrimaryButton(
        label: 'Save',
        busy: _busy,
        onPressed: () async {
          final iso = parseDobInput(_iso);
          if (iso == null || dobError(iso) != null) {
            setState(() => _showError = true);
            scrollToFirstError(context);
            return;
          }
          setState(() => _busy = true);
          try {
            await ref.read(pocketMemberRepositoryProvider).updateProfile({
              'date_of_birth': iso,
            });
            final parsed = DateTime.tryParse(iso);
            if (parsed != null) {
              final now = DateTime.now();
              var age = now.year - parsed.year;
              if (now.month < parsed.month ||
                  (now.month == parsed.month && now.day < parsed.day)) {
                age--;
              }
              if (age < 18) {
                final ui = ref.read(pocketUiProvider);
                await ref.read(pocketUiProvider.notifier).patch(
                      ui.copyWith(guardianConsent: false),
                    );
              }
            }
            await ref.read(memberDashboardProvider.notifier).refresh();
            if (context.mounted) context.pop();
          } catch (e) {
            if (context.mounted) _showSaveError(context, e);
          } finally {
            if (mounted) setState(() => _busy = false);
          }
        },
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PocketFieldLabel('Date of birth'),
          PocketDobField(
            iso: _iso,
            errorText: _showError ? dobError(_iso) : null,
            onPicked: (iso) => setState(() => _iso = iso),
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.canvasGrey,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Text(
              'If the new date makes you under 18, a parent or guardian must agree before your next workout. Until then, workouts can\'t start.',
              style: TextStyle(color: AppColors.muted, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}

class GenderEditScreen extends ConsumerStatefulWidget {
  const GenderEditScreen({super.key});

  @override
  ConsumerState<GenderEditScreen> createState() => _GenderEditScreenState();
}

class _GenderEditScreenState extends ConsumerState<GenderEditScreen> {
  /// Empty until one is saved or chosen.
  late String _gender;
  var _busy = false;
  var _showError = false;

  @override
  void initState() {
    super.initState();
    _gender = memberGender(ref.read(memberDashboardProvider).value?.profile);
  }

  @override
  Widget build(BuildContext context) {
    return _SettingsScaffold(
      title: 'Gender',
      action: PocketPrimaryButton(
        label: 'Save',
        busy: _busy,
        onPressed: () async {
          if (_gender.isEmpty) {
            setState(() => _showError = true);
            scrollToFirstError(context);
            return;
          }
          setState(() => _busy = true);
          try {
            await ref.read(pocketMemberRepositoryProvider).updateProfile({
              'gender': _gender,
            });
            await ref.read(memberDashboardProvider.notifier).refresh();
            if (context.mounted) context.pop();
          } catch (e) {
            if (context.mounted) _showSaveError(context, e);
          } finally {
            if (mounted) setState(() => _busy = false);
          }
        },
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final option in const [
            ('male', 'Male'),
            ('female', 'Female'),
            ('other', 'Other'),
            ('prefer_not', 'Prefer not to say'),
          ])
            PocketChoiceCard(
              title: option.$2,
              selected: _gender == option.$1,
              onTap: () => setState(() => _gender = option.$1),
            ),
          if (_showError && _gender.isEmpty) ...[
            const PocketFieldError('Choose a gender.'),
            const SizedBox(height: 12),
          ],
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.canvasGrey,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Text(
              'Chooses your exercise videos and body figure: male for Male and Prefer not to say, female for Female and Other. It never changes your plan, exercises or calories.',
              style: TextStyle(color: AppColors.muted, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}

class MyBodyScreen extends ConsumerStatefulWidget {
  const MyBodyScreen({super.key});

  @override
  ConsumerState<MyBodyScreen> createState() => _MyBodyScreenState();
}

class _MyBodyScreenState extends ConsumerState<MyBodyScreen> {
  late final TextEditingController _height;
  final _feet = TextEditingController();
  final _inches = TextEditingController();

  /// Always cm. The fields only show it in the chosen unit.
  var _heightCm = 0.0;
  late final TextEditingController _weight;

  /// Always kg, like [_heightCm]. Null when the field has no number.
  double? _weightKg;
  String _weightUnit = 'kg';
  String _heightUnit = 'cm';
  var _busy = false;
  var _showErrors = false;

  String? get _weightError {
    final kg = _weightKg;
    return weightError(
      kg == null ? null : weightFromKg(kg, _weightUnit),
      unit: _weightUnit,
    );
  }

  @override
  void initState() {
    super.initState();
    final profile = ref.read(memberDashboardProvider).value?.profile ?? {};
    final nested = memberProfileMap(profile);
    _heightCm = parseNumber('${nested['height_cm'] ?? ''}') ?? 0;
    _height = TextEditingController(
      text: _heightCm <= 0 ? '' : '${_heightCm.round()}',
    );
    _weightUnit = ref.read(final9PrefsProvider).prefs.weightUnit;
    // The profile is always in kg; the field shows the chosen unit.
    final kg = parseNumber('${nested['weight_kg'] ?? ''}') ?? 0;
    _weightKg = kg <= 0 ? null : kg;
    _weight = TextEditingController(
      text: kg <= 0 ? '' : formatOneDecimal(weightFromKg(kg, _weightUnit)),
    );
  }

  @override
  void dispose() {
    _height.dispose();
    _feet.dispose();
    _inches.dispose();
    _weight.dispose();
    super.dispose();
  }

  void _setWeightUnit(String unit) {
    if (_weightUnit == unit) return;
    setState(() {
      _weight.text = convertWeightText(_weight.text, _weightUnit, unit);
      _weightUnit = unit;
    });
  }

  void _readWeight(String text) {
    final value = parseNumber(text);
    setState(() {
      _weightKg = value == null ? null : weightToKg(value, _weightUnit);
    });
  }

  void _setHeightUnit(String unit) {
    if (_heightUnit == unit) return;
    setState(() {
      _heightUnit = unit;
      final blank = _heightCm <= 0;
      final imperial = feetInchesFromCm(_heightCm);
      _height.text = blank ? '' : '${_heightCm.round()}';
      _feet.text = blank ? '' : '${imperial.feet}';
      _inches.text = blank ? '' : '${imperial.inches}';
    });
  }

  void _readHeight() {
    setState(() {
      _heightCm = _heightUnit == 'ft'
          ? cmFromFeetInchesText(_feet.text, _inches.text)
          : parseNumber(_height.text) ?? 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final heightError = _showErrors ? heightCmError(_heightCm) : null;
    final imperialErrors = heightError == null
        ? (feet: null, inches: null)
        : feetInchesErrors(_feet.text, _inches.text);
    return _SettingsScaffold(
      title: 'My Body',
      action: PocketPrimaryButton(
        label: 'Save',
        busy: _busy,
        onPressed: () async {
          if (_weightError != null || heightCmError(_heightCm) != null) {
            setState(() => _showErrors = true);
            scrollToFirstError(context);
            return;
          }
          final weightKg = _weightKg!;
          setState(() => _busy = true);
          try {
            await ref.read(pocketMemberRepositoryProvider).updateProfile({
              'height_cm': _heightCm,
              'weight_kg': weightKg,
            });
            final prefs = ref.read(final9PrefsProvider).prefs;
            await ref.read(final9PrefsProvider.notifier).patch(
                  prefs.copyWith(weightUnit: _weightUnit),
                  markDirty: false,
                );
            await ref.read(memberDashboardProvider.notifier).refresh();
            if (context.mounted) context.pop();
          } catch (e) {
            if (context.mounted) _showSaveError(context, e);
          } finally {
            if (mounted) setState(() => _busy = false);
          }
        },
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('WEIGHT', style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: PocketPill(
                  label: 'kg',
                  selected: _weightUnit == 'kg',
                  onTap: () => _setWeightUnit('kg'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: PocketPill(
                  label: 'lb',
                  selected: _weightUnit == 'lb',
                  onTap: () => _setWeightUnit('lb'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const PocketFieldLabel('Body weight'),
          PocketTextField(
            controller: _weight,
            errorText: _showErrors ? _weightError : null,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: weightInputFormatters,
            onChanged: _readWeight,
          ),
          const Text(
            'Asked again every 10 workouts',
            style: TextStyle(color: AppColors.muted, fontSize: 12),
          ),
          const SizedBox(height: 14),
          const Text('HEIGHT', style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: PocketPill(
                  label: 'cm',
                  selected: _heightUnit == 'cm',
                  onTap: () => _setHeightUnit('cm'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: PocketPill(
                  label: 'ft / in',
                  selected: _heightUnit == 'ft',
                  onTap: () => _setHeightUnit('ft'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const PocketFieldLabel('Height'),
          if (_heightUnit == 'ft')
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: PocketTextField(
                    controller: _feet,
                    hint: 'ft',
                    errorText: imperialErrors.feet,
                    inputFormatters: [NumberInputFormatter(digits: 1)],
                    keyboardType: TextInputType.number,
                    onChanged: (_) => _readHeight(),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: PocketTextField(
                    controller: _inches,
                    hint: 'in',
                    errorText: imperialErrors.inches,
                    inputFormatters: [NumberInputFormatter(digits: 2)],
                    keyboardType: TextInputType.number,
                    onChanged: (_) => _readHeight(),
                  ),
                ),
              ],
            )
          else
            PocketTextField(
              controller: _height,
              errorText: heightError,
              inputFormatters: [NumberInputFormatter(digits: 3)],
              keyboardType: TextInputType.number,
              onChanged: (_) => _readHeight(),
            ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.peach,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const Text('BMI', style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700)),
                const Spacer(),
                Text(
                  bmiText(_weightKg, _heightCm),
                  style: const TextStyle(
                    color: AppColors.navy,
                    fontWeight: FontWeight.w800,
                    fontSize: 22,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class FavouritesScreen extends ConsumerWidget {
  const FavouritesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ui = ref.watch(pocketUiProvider);
    return _SettingsScaffold(
      title: 'Favourites',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (ui.favourites.isEmpty)
            const Text(
              'No favourites yet. Tap the heart on an exercise to save it here.',
              style: TextStyle(color: AppColors.muted, height: 1.35),
            ),
          for (final name in ui.favourites) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  ExerciseThumb(
                    view: ExerciseView.fromMap({
                      'name': name,
                      'muscle': ui.favouriteDetails[name]?.muscle ?? '',
                      'image_url': ui.favouriteDetails[name]?.imageUrl ?? '',
                      'block': ui.favouriteDetails[name]?.type == 'Core'
                          ? 'core'
                          : ui.favouriteDetails[name]?.type == 'Pro Workout'
                              ? 'pro'
                              : 'equipment',
                    }),
                    size: 52,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      name,
                      style: const TextStyle(
                        color: AppColors.navy,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  FavouriteHeart(
                    exercise: {
                      'name': name,
                      'muscle': ui.favouriteDetails[name]?.muscle ?? '',
                      'block': ui.favouriteDetails[name]?.type == 'Core'
                          ? 'core'
                          : ui.favouriteDetails[name]?.type == 'Pro Workout'
                              ? 'pro'
                              : 'equipment',
                      'category': ui.favouriteDetails[name]?.type == 'Pro Workout'
                          ? 'mobility'
                          : 'strength',
                    },
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class DontShowAgainScreen extends ConsumerStatefulWidget {
  const DontShowAgainScreen({super.key});

  @override
  ConsumerState<DontShowAgainScreen> createState() => _DontShowAgainScreenState();
}

class _DontShowAgainScreenState extends ConsumerState<DontShowAgainScreen> {
  String? _openFor;
  List<Map<String, dynamic>> _rows = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await ref.read(pocketMemberRepositoryProvider).memberApi.fetchDontShow();
      final items = res['items'] ?? res['dont_show'];
      if (items is List && mounted) {
        setState(() {
          _rows = [
            for (final item in items)
              if (item is Map) Map<String, dynamic>.from(item),
          ];
        });
        final prefs = ref.read(final9PrefsProvider).prefs;
        await ref.read(final9PrefsProvider.notifier).patch(
              prefs.copyWith(
                dontShowAgainIds: [
                  for (final row in _rows) '${row['exercise_id'] ?? row['name'] ?? ''}',
                ].where((id) => id.isNotEmpty).toList(),
              ),
              markDirty: false,
            );
        return;
      }
    } catch (_) {}
    final ids = ref.read(final9PrefsProvider).prefs.dontShowAgainIds;
    if (!mounted) return;
    setState(() {
      _rows = [
        for (final id in ids) {'exercise_id': id, 'name': id},
      ];
    });
  }

  Future<void> _showAgain(Map<String, dynamic> row) async {
    final id = '${row['exercise_id'] ?? row['name'] ?? ''}';
    var laterReason = '';
    try {
      final res = await ref
          .read(pocketMemberRepositoryProvider)
          .memberApi
          .showAgainNow(id);
      if (res['restored'] != true) {
        laterReason = '${res['reason'] ?? 'Later is used.'}';
      }
      await ref.read(memberDashboardProvider.notifier).refresh();
    } catch (_) {
      laterReason = 'Could not put it back now, so Later is used.';
    }
    final remaining = [
      for (final item in _rows)
        if ('${item['exercise_id'] ?? item['name']}' != id) item,
    ];
    if (laterReason.isNotEmpty && mounted) {
      showPocketNotice(context, laterReason, error: true);
    }
    final prefs = ref.read(final9PrefsProvider).prefs;
    await ref.read(final9PrefsProvider.notifier).patch(
          prefs.copyWith(
            dontShowAgainIds: [
              for (final item in remaining)
                '${item['exercise_id'] ?? item['name'] ?? ''}',
            ].where((v) => v.isNotEmpty).toList(),
          ),
          markDirty: false,
        );
    if (mounted) {
      setState(() {
        _rows = remaining;
        _openFor = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return _SettingsScaffold(
      title: "Don't show again",
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Exercises you swapped with "I don\'t like it". Tap Show again to bring one back.',
            style: TextStyle(color: AppColors.muted, height: 1.35),
          ),
          const SizedBox(height: 12),
          if (rows.isEmpty)
            const Text(
              'No exercises on this list.',
              style: TextStyle(color: AppColors.muted),
            ),
          for (final row in rows) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  ExerciseThumb(
                    view: ExerciseView.fromMap({
                      ...row,
                      'name': row['name'] ?? row['exercise_id'],
                    }),
                    size: 52,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${row['name'] ?? row['exercise_id'] ?? ''}',
                          style: const TextStyle(
                            color: AppColors.navy,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const Text('Swapped', style: TextStyle(color: AppColors.muted, fontSize: 12)),
                      ],
                    ),
                  ),
                  OutlinedButton(
                    onPressed: () => setState(
                      () => _openFor = '${row['exercise_id'] ?? row['name']}',
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.orange,
                      side: const BorderSide(color: AppColors.orange),
                      minimumSize: const Size(0, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(99)),
                    ),
                    child: const Text(
                      'Show again',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
            if (_openFor == '${row['exercise_id'] ?? row['name']}')
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.canvasGrey,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Show again: Now or Later?',
                      style: TextStyle(
                        color: AppColors.navy,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Now: back in its place in your current plan. Later: from your next new plan.',
                      style: TextStyle(color: AppColors.muted, height: 1.35),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: PocketPrimaryButton(
                            label: 'Now',
                            onPressed: () => _showAgain(row),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: PocketGhostButton(
                            label: 'Later',
                            onPressed: () => setState(() => _openFor = null),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class WorkoutRemindersScreen extends ConsumerWidget {
  const WorkoutRemindersScreen({super.key});

  static const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(final9PrefsProvider).prefs;
    final ui = ref.watch(pocketUiProvider);
    final times = ui.weekdayTimes.isEmpty
        ? {for (final day in _days) day: 'Usual'}
        : ui.weekdayTimes;
    final dash = ref.watch(memberDashboardProvider).value;
    final week = dash == null || !dash.hasActivePlan
        ? const <String>[]
        : [
            for (var i = 1; i <= 7; i++)
              if (dash
                  .slotFor(dash.todayDate.add(Duration(days: i - dash.todayDate.weekday)))
                  .isWorkout)
                shortWeekday(i),
          ];
    final split = times.values.any((value) => value != 'Usual');
    return _SettingsScaffold(
      title: 'Workout reminders',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CheckLine(
            title: 'Workout reminders',
            subtitle: 'On plan days only',
            value: prefs.reminderEnabled,
            onChanged: (v) async {
              final container = ProviderScope.containerOf(context, listen: false);
              final saved = await ref
                  .read(final9PrefsProvider.notifier)
                  .saveReminder(on: v);
              if (!saved) {
                if (context.mounted) {
                  showPocketNotice(context, 'Could not save. Try again.', error: true);
                }
                return;
              }
              if (!v) return;
              final allowed = await PhoneNotifications.request();
              container.invalidate(localNoticeStateProvider);
              if (!allowed && context.mounted) {
                showPocketNotice(
                  context,
                  'Phone notifications are off. Turn them on in your phone settings to get reminders.',
                );
              }
            },
          ),
          if (week.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'This week: ${week.join(', ')}',
              style: const TextStyle(color: AppColors.muted, height: 1.35),
            ),
          ],
          const SizedBox(height: 12),
          const PocketFieldLabel('Usual time'),
          InkWell(
            onTap: () async {
              final picked = await showTimePicker(
                context: context,
                initialTime: TimeOfDay(hour: prefs.reminderHour, minute: prefs.reminderMinute),
              );
              if (picked == null) return;
              final saved = await ref
                  .read(final9PrefsProvider.notifier)
                  .saveReminder(hour: picked.hour, minute: picked.minute);
              if (!saved && context.mounted) {
                showPocketNotice(context, 'Could not save. Try again.', error: true);
              }
            },
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Text(
                formatReminderTime(prefs.reminderHour, prefs.reminderMinute),
                style: const TextStyle(color: AppColors.navy, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(height: 14),
          _CheckLine(
            title: 'Different time on some days',
            value: split,
            onChanged: (v) => ref.read(pocketUiProvider.notifier).patch(
                  ui.copyWith(
                    weekdayTimes: v
                        ? {
                            for (final day in _days)
                              day: day == 'Sun' ? 'Off' : 'Usual',
                          }
                        : {for (final day in _days) day: 'Usual'},
                  ),
                ),
          ),
          if (split) ...[
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Material(
                color: AppColors.transparent,
                child: Column(
                children: [
                  for (final day in _days)
                    ListTile(
                      title: Text(day, style: const TextStyle(fontWeight: FontWeight.w700)),
                      trailing: Text(
                        times[day] ?? 'Usual',
                        style: TextStyle(
                          color: (times[day] ?? 'Usual') == 'Usual'
                              ? AppColors.muted
                              : AppColors.orange,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      onTap: () async {
                        final picked = await showTimePicker(
                          context: context,
                          initialTime: TimeOfDay(
                            hour: prefs.reminderHour,
                            minute: prefs.reminderMinute,
                          ),
                        );
                        if (picked == null) return;
                        await ref.read(pocketUiProvider.notifier).patch(
                              ui.copyWith(
                                weekdayTimes: {
                                  ...times,
                                  day: formatReminderTime(picked.hour, picked.minute),
                                },
                              ),
                            );
                      },
                      onLongPress: () => ref.read(pocketUiProvider.notifier).patch(
                            ui.copyWith(weekdayTimes: {...times, day: 'Off'}),
                          ),
                    ),
                  TextButton(
                    onPressed: () => ref.read(pocketUiProvider.notifier).patch(
                          ui.copyWith(
                            weekdayTimes: {for (final day in _days) day: 'Usual'},
                          ),
                        ),
                    child: const Text(
                      'Copy to all days',
                      style: TextStyle(color: AppColors.orange, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            reminderPreviewCopy(
              hour: prefs.reminderHour,
              emojis: ui.reminderEmojis,
            ),
            style: const TextStyle(color: AppColors.muted, height: 1.35),
          ),
          const SizedBox(height: 12),
          _CheckLine(
            title: 'Emojis in messages',
            value: ui.reminderEmojis,
            onChanged: (v) =>
                ref.read(pocketUiProvider.notifier).patch(ui.copyWith(reminderEmojis: v)),
          ),
        ],
      ),
    );
  }
}

class _CheckLine extends StatelessWidget {
  const _CheckLine({
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: AppColors.navy,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (subtitle != null)
                    Text(subtitle!, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                ],
              ),
            ),
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: value ? AppColors.orange : AppColors.transparent,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: value ? AppColors.orange : AppColors.navy,
                  width: 1.4,
                ),
              ),
              child: value
                  ? const Icon(Icons.check, size: 16, color: AppColors.onOrange)
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

class SafetyWarningScreen extends ConsumerStatefulWidget {
  const SafetyWarningScreen({super.key});

  @override
  ConsumerState<SafetyWarningScreen> createState() => _SafetyWarningScreenState();
}

class _SafetyWarningScreenState extends ConsumerState<SafetyWarningScreen> {
  var _asked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _ask());
  }

  Future<void> _ask() async {
    if (_asked || !mounted) return;
    _asked = true;
    final prefs = ref.read(final9PrefsProvider).prefs;
    final locked = prefs.medicalProblems.isNotEmpty;
    final off = await showCanvasSheet<bool>(
      context: context,
      child: CanvasSheetBody(
        title: 'Turn off the safety warning?',
        children: [
          const Text(
            'You can turn the safety warning back on at any time in Settings → Off/On. Always stop if you feel chest pain, dizziness or severe breathlessness.',
            style: TextStyle(color: AppColors.muted, height: 1.35),
          ),
          const SizedBox(height: 8),
          const Text(
            "Can't be turned off while a medical problem is ticked.",
            style: TextStyle(color: AppColors.muted, fontSize: 12),
          ),
          const SizedBox(height: 12),
          PocketPrimaryButton(
            label: 'Turn off',
            onPressed: locked ? null : () => Navigator.pop(context, true),
          ),
          const SizedBox(height: 8),
          PocketGhostButton(
            label: 'Keep it on',
            onPressed: () => Navigator.pop(context, false),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (off == true && !locked) {
      await ref.read(final9PrefsProvider.notifier).patch(
            prefs.copyWith(safetyWarningEnabled: false),
            markDirty: false,
          );
    }
    if (mounted) context.go('/app/settings');
  }

  @override
  Widget build(BuildContext context) {
    return const SettingsScreen();
  }
}

class LegalScreen extends ConsumerWidget {
  const LegalScreen({super.key, required this.kind});

  final String kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final title = kind == 'consent' ? 'Platform consent' : 'Terms and privacy';
    final content = ref.watch(memberDashboardProvider).value?.content ?? const {};
    final body = kind == 'consent'
        ? contentCopy(
            content,
            'legal.consent',
            'Before you start Pocket is a fitness platform that gives general workout plans. It is not medical advice. Please check with your doctor, physiotherapist or a qualified fitness professional before starting any workout or plan. Exercise within your limits and stop if you feel pain, dizziness or unwell. You use the workouts and plans at your own risk. Pocket is not responsible for any injury or health problem that results from using them. Your health answers (injuries and medical conditions) are used only to build a safe plan for you. Authorised Pocket staff can see them only to help you or fix a problem, and every view is recorded. Your app activity (log-ins, screens, workouts, payments, messages) is kept for 3 days so staff can help you or fix a problem, then deleted (your plan, workout history and payment records stay).',
          )
        : contentCopy(
            content,
            'legal.terms',
            'Pocket is a workout planner. It does not replace a doctor, physiotherapist or a qualified fitness professional.',
          );
    return _SettingsScaffold(
      title: title,
      child: Text(body, style: const TextStyle(color: AppColors.navy, height: 1.45)),
    );
  }
}
