from pathlib import Path

ROOT = Path(r"d:\Rajesh Rajpoot\Projecs\Mobile Apps\GYM\flutter-pocket-app")
P = ROOT / "lib/features/plan_setup/presentation/plan_flow_screens.dart"
t = P.read_text(encoding="utf-8")

if "custom_plan_draft_store.dart" not in t:
    t = t.replace(
        "import '../data/final9_prefs_store.dart';",
        "import '../data/custom_plan_draft_store.dart';\nimport '../data/final9_prefs_store.dart';",
    )

if "_baselineSnapshot" not in t:
    t = t.replace(
        "  final _picks = <int, Set<String>>{};\n  var _loaded = false;",
        "  final _picks = <int, Set<String>>{};\n  final _draftStore = CustomPlanDraftStore();\n  var _loaded = false;\n  String _baselineSnapshot = '';",
    )

methods = '''
  void _captureBaseline() {
    _baselineSnapshot =
        CustomPlanDraftStore.snapshot(days: _days, picks: _picks);
  }

  bool get _isDirty =>
      CustomPlanDraftStore.snapshot(days: _days, picks: _picks) !=
      _baselineSnapshot;

  Future<void> _persistDraft() async {
    await _draftStore.save(
      area: CustomPlanDraftStore.areaFromPlanName(_planName),
      planName: _planName,
      days: _days,
      picks: _picks,
    );
  }

  Future<void> _onBackAttempt() async {
    if (!_isDirty) {
      if (!mounted) return;
      pocketBack(context, fallback: '/app/custom-plans');
      return;
    }
    final choice = await showCanvasSheet<String>(
      context: context,
      child: CanvasSheetBody(
        title: 'Save your Custom plan?',
        children: [
          const Text(
            'Muscle picks are saved on this phone until you tap Save plan. Save to the server, discard, or keep editing.',
            style: TextStyle(color: AppColors.muted, height: 1.35),
          ),
          const SizedBox(height: 14),
          PocketPrimaryButton(
            label: 'Save plan',
            onPressed: () => Navigator.pop(context, 'save'),
          ),
          const SizedBox(height: 8),
          PocketGhostButton(
            label: 'Discard changes',
            onPressed: () => Navigator.pop(context, 'discard'),
          ),
          const SizedBox(height: 8),
          PocketGhostButton(
            label: 'Keep editing',
            onPressed: () => Navigator.pop(context, 'keep'),
          ),
        ],
      ),
    );
    if (!mounted || choice == null || choice == 'keep') return;
    if (choice == 'save') {
      await _save();
      return;
    }
    if (choice == 'discard') {
      await _draftStore.clear(
        CustomPlanDraftStore.areaFromPlanName(_planName),
      );
      if (!mounted) return;
      pocketBack(context, fallback: '/app/custom-plans');
    }
  }

'''

if "_onBackAttempt" not in t:
    t = t.replace("  bool _labelInArea(String label) {", methods + "  bool _labelInArea(String label) {")

old_hydrate = """  Future<void> _hydrateFromStore() async {
    List<dynamic> decoded = const [];
    try {
      final res = await ref.read(pocketMemberRepositoryProvider).memberApi.fetchCustomPlans();"""

new_hydrate = """  Future<void> _hydrateFromStore() async {
    if (!widget.startBlank) {
      final area = CustomPlanDraftStore.areaFromPlanName(_planName);
      final draft = await _draftStore.load(area);
      if (draft != null && '${draft['name']}' == _planName) {
        final picks = CustomPlanDraftStore.picksFromDraft(draft);
        final draftDays = (draft['days'] as num?)?.toInt() ?? picks.length;
        if (mounted) {
          setState(() {
            _days = _clampDays(draftDays);
            _picks
              ..clear()
              ..addAll(picks);
            for (var d = 1; d <= _days; d++) {
              _picks.putIfAbsent(d, () => <String>{});
            }
            _loaded = true;
          });
          _captureBaseline();
        }
        return;
      }
    }
    List<dynamic> decoded = const [];
    try {
      final res = await ref.read(pocketMemberRepositoryProvider).memberApi.fetchCustomPlans();"""

if "draft['name']" not in t:
    t = t.replace(old_hydrate, new_hydrate)

# After server hydrate setState _loaded = true, add capture baseline
t = t.replace(
    """        _loaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => _loaded = true);
    }
  }

  bool _labelInArea""",
    """        _loaded = true;
      });
      _captureBaseline();
    } catch (_) {
      if (mounted) setState(() => _loaded = true);
    }
  }

  bool _labelInArea""",
)

# startBlank path - capture after apply stored
t = t.replace(
    "      if (widget.startBlank && mounted) setState(() => _loaded = true);\n      return;\n    }\n    final prefs = await SharedPreferences.getInstance();",
    "      if (widget.startBlank && mounted) {\n        setState(() => _loaded = true);\n        _captureBaseline();\n      }\n      return;\n    }\n    final prefs = await SharedPreferences.getInstance();",
)

t = t.replace(
    "      if (widget.startBlank) _loaded = true;\n    });\n  }\n\n  Future<void> _hydrateFromStore()",
    "      if (widget.startBlank) {\n        _loaded = true;\n        _captureBaseline();\n      }\n    });\n  }\n\n  Future<void> _hydrateFromStore()",
)

# muscle picker persist
t = t.replace(
    """    setState(() {
      _picks.putIfAbsent(day, () => <String>{}).add(choice);
    });
  }

  Future<void> _save() async {""",
    """    setState(() {
      _picks.putIfAbsent(day, () => <String>{}).add(choice);
    });
    await _persistDraft();
  }

  Future<void> _save() async {""",
)

# save clear draft
t = t.replace(
    """    await prefs.setInt('pocket_days_per_week', _days);
    if (!mounted) return;
    context.push(
      hadDesigned ? '/app/replace-consent' : '/app/replace-consent?fresh=1',
    );
  }

  String _monthShort(int month) {""",
    """    await prefs.setInt('pocket_days_per_week', _days);
    await _draftStore.clear(area);
    _captureBaseline();
    if (!mounted) return;
    context.push(
      hadDesigned ? '/app/replace-consent' : '/app/replace-consent?fresh=1',
    );
  }

  String _monthShort(int month) {""",
)

# day pill persist
t = t.replace(
    """                                    onTap: () => setState(() {
                                      _days = day;
                                      for (var d = 1; d <= _days; d++) {
                                        _picks.putIfAbsent(d, () => <String>{});
                                      }
                                      _picks.removeWhere(
                                        (key, _) => key > _days,
                                      );
                                    }),""",
    """                                    onTap: () {
                                      setState(() {
                                        _days = day;
                                        for (var d = 1; d <= _days; d++) {
                                          _picks.putIfAbsent(
                                            d,
                                            () => <String>{},
                                          );
                                        }
                                        _picks.removeWhere(
                                          (key, _) => key > _days,
                                        );
                                      });
                                      _persistDraft();
                                    },""",
)

# remove muscle persist
t = t.replace(
    """                                      onTap: () => setState(
                                        () => _picks[day]?.remove(muscle),
                                      ),""",
    """                                      onTap: () {
                                        setState(
                                          () => _picks[day]?.remove(muscle),
                                        );
                                        _persistDraft();
                                      },""",
)

# header back
t = t.replace(
    """              onBack: () => pocketBack(context, fallback: '/app/custom-plans'),
            ),
            Expanded(
              child: !_loaded
                  ? const Center(
                      child: CircularProgressIndicator(color: AppColors.orange),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                      children: [
                        const Text(
                          'DAYS A WEEK',""",
    """              onBack: () => _onBackAttempt(),
            ),
            Expanded(
              child: !_loaded
                  ? const Center(
                      child: CircularProgressIndicator(color: AppColors.orange),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                      children: [
                        const Text(
                          'DAYS A WEEK',""",
)

# Wrap Scaffold in PopScope for CustomSetup only - unique string with title $_planName · Custom
if "PopScope" not in t.split("class _CustomSetupScreenState")[1].split("class ")[0]:
    t = t.replace(
        """    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            PocketNavHeader(
              title: '$_planName · Custom',
              onBack: () => _onBackAttempt(),""",
        """    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        await _onBackAttempt();
      },
      child: Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            PocketNavHeader(
              title: '$_planName · Custom',
              onBack: () => _onBackAttempt(),""",
    )
    # close PopScope - find PocketMemberTabs for custom setup at end of build - harder
    # Look for Save plan button section and closing of CustomSetup build

# Find end of CustomSetupScreen build - after PocketMemberTabs(selected: 2) for custom setup
marker = """              child: PocketPrimaryButton(label: 'Save plan', onPressed: _save),
            ),
          ],
        ),
      ),
    );
  }
}

class ReplaceConsentScreen"""
if marker in t and "child: Scaffold(" in t and t.count("PopScope") < 2:
    t = t.replace(
        marker,
        """              child: PocketPrimaryButton(label: 'Save plan', onPressed: _save),
            ),
          ],
        ),
      ),
    ),
    );
  }
}

class ReplaceConsentScreen""",
    )

# initState startBlank capture
if "widget.startBlank) {" in t and "_captureBaseline" in t:
    pass

P.write_text(t, encoding="utf-8")
print("custom draft patched", P)