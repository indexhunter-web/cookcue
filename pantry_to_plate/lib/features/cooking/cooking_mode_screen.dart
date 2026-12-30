import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../core/data/kitchen_repository.dart';
import '../../core/models/dish.dart';
import '../../core/models/pantry_item.dart';
import '../../core/models/user_profile.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/ingredient_matcher.dart';
import '../../core/widgets/dish_photo.dart';
import '../../core/widgets/soft_3d_card.dart';

class CookingModeScreen extends ConsumerStatefulWidget {
  const CookingModeScreen({
    super.key,
    required this.dish,
    required this.mealType,
  });

  final Dish dish;
  final MealType mealType;

  @override
  ConsumerState<CookingModeScreen> createState() => _CookingModeScreenState();
}

class _CookingModeScreenState extends ConsumerState<CookingModeScreen> {
  final Set<int> _checkedSteps = {};
  final Map<String, TextEditingController> _qtyControllers = {};
  int _currentStep = 0;

  Timer? _timer;
  int _remainingSeconds = 0;
  bool _timerRunning = false;
  bool _finishing = false;

  final AudioPlayer _chimePlayer = AudioPlayer();
  final FlutterTts _tts = FlutterTts();
  final SpeechToText _speech = SpeechToText();
  bool _listening = false;
  String? _voiceStatus;

  @override
  void initState() {
    super.initState();
    for (final ing in widget.dish.ingredients) {
      _qtyControllers[ing.name] = TextEditingController(
        text: ing.quantity == ing.quantity.roundToDouble()
            ? ing.quantity.toInt().toString()
            : ing.quantity.toString(),
      );
    }
    _initVoice();
  }

  Future<void> _initVoice() async {
    try {
      final lang = ref.read(appStringsProvider).lang;
      await _tts.setLanguage(lang.localeCode);
      await _tts.setSpeechRate(0.48);
    } catch (_) {}
  }

  @override
  void dispose() {
    _timer?.cancel();
    _chimePlayer.dispose();
    try {
      _tts.stop();
      _speech.stop();
    } catch (_) {}
    for (final c in _qtyControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _speak(String text) async {
    try {
      await _tts.stop();
      await _tts.speak(text);
    } catch (_) {}
  }

  Future<void> _speakCurrentStep() async {
    if (widget.dish.steps.isEmpty) {
      await _speak('No steps saved for ${widget.dish.name}.');
      return;
    }
    final stepText = widget.dish.steps[_currentStep];
    await _speak('Step ${_currentStep + 1}. $stepText');
  }

  Future<void> _toggleVoiceListen() async {
    if (_listening) {
      try {
        await _speech.stop();
      } catch (_) {}
      setState(() => _listening = false);
      return;
    }

    try {
      final available = await _speech.initialize();
      if (!available) {
        if (mounted) {
          setState(() => _voiceStatus = 'Speech recognition unavailable.');
        }
        return;
      }
      final locale = ref.read(appStringsProvider).lang.localeCode;
      setState(() {
        _listening = true;
        _voiceStatus = 'Listening ("next step", "repeat", "start timer")...';
      });
      await _speech.listen(
        listenOptions: SpeechListenOptions(localeId: locale),
        onResult: (result) {
          if (!result.finalResult) return;
          if (mounted) setState(() => _listening = false);
          _handleVoiceUtterance(result.recognizedWords);
        },
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _listening = false;
          _voiceStatus = 'Voice error: $e';
        });
      }
    }
  }

  Future<void> _handleVoiceUtterance(String raw) async {
    final text = raw.trim();
    if (text.isEmpty) return;
    final lower = text.toLowerCase();

    if (lower.contains('next')) {
      if (_currentStep + 1 < widget.dish.steps.length) {
        setState(() {
          _checkedSteps.add(_currentStep);
          _currentStep += 1;
          _voiceStatus = 'Moved to step ${_currentStep + 1}';
        });
        await _speakCurrentStep();
      } else {
        setState(() => _voiceStatus = 'Already on the last step.');
        await _speak('You are on the final step.');
      }
      return;
    }

    if (lower.contains('previous') || lower.contains('back')) {
      if (_currentStep > 0) {
        setState(() {
          _currentStep -= 1;
          _voiceStatus = 'Back to step ${_currentStep + 1}';
        });
        await _speakCurrentStep();
      }
      return;
    }

    if (lower.contains('repeat') || lower.contains('read')) {
      setState(() => _voiceStatus = 'Repeating step ${_currentStep + 1}');
      await _speakCurrentStep();
      return;
    }

    if (lower.contains('timer')) {
      final match = RegExp(r'(\d+)').firstMatch(lower);
      final mins = int.tryParse(match?.group(1) ?? '') ?? 5;
      _startTimer(mins);
      setState(() => _voiceStatus = 'Started $mins minute timer');
      await _speak('Started a $mins minute timer.');
      return;
    }

    // Otherwise ask the backend Voice Assistant and speak the answer.
    setState(() => _voiceStatus = 'Asked: "$text"');
    try {
      final lang = ref.read(appStringsProvider).lang.aiLanguageName;
      final answer = await ref
          .read(aiServiceProvider)
          .answerCookingQuestion(
            dish: widget.dish,
            currentStepIndex: _currentStep,
            question: text,
            languageName: lang,
          );
      if (mounted) setState(() => _voiceStatus = answer);
      await _speak(answer);
    } catch (e) {
      if (mounted) setState(() => _voiceStatus = e.toString());
    }
  }

  void _startTimer(int minutes) {
    _timer?.cancel();
    setState(() {
      _remainingSeconds = minutes * 60;
      _timerRunning = true;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_remainingSeconds <= 1) {
        timer.cancel();
        setState(() {
          _remainingSeconds = 0;
          _timerRunning = false;
        });
        _playDoneChime();
      } else {
        setState(() => _remainingSeconds -= 1);
      }
    });
  }

  void _togglePause() {
    if (_timerRunning) {
      _timer?.cancel();
      setState(() => _timerRunning = false);
    } else if (_remainingSeconds > 0) {
      setState(() => _timerRunning = true);
      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }
        if (_remainingSeconds <= 1) {
          timer.cancel();
          setState(() {
            _remainingSeconds = 0;
            _timerRunning = false;
          });
          _playDoneChime();
        } else {
          setState(() => _remainingSeconds -= 1);
        }
      });
    }
  }

  void _resetTimer() {
    _timer?.cancel();
    setState(() {
      _remainingSeconds = 0;
      _timerRunning = false;
    });
  }

  Future<void> _playDoneChime() async {
    try {
      await _chimePlayer.play(AssetSource('sounds/cookcue_chime.wav'));
    } catch (_) {}
  }

  String _formatTimer(int totalSeconds) {
    final mins = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final secs = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  Future<void> _confirmAndDeductPantry() async {
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.canvas,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.78,
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              20,
              20,
              MediaQuery.of(context).viewInsets.bottom + 20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Confirm pantry quantities used',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 6),
                Text(
                  'Items reaching zero will automatically be added to your shopping list.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 14),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: widget.dish.ingredients.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final ing = widget.dish.ingredients[index];
                      return Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${ing.name} (${ing.unit})',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          SizedBox(
                            width: 88,
                            child: TextFormField(
                              controller: _qtyControllers[ing.name],
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('Confirm & update pantry'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (confirmed != true) return;
    final user = ref.read(authStateProvider).value;
    if (user == null) return;

    setState(() => _finishing = true);
    try {
      final deductions = widget.dish.ingredients.map((ing) {
        final raw = _qtyControllers[ing.name]?.text.trim() ?? '0';
        final qty = double.tryParse(raw) ?? ing.quantity;
        return IngredientDeduction(
          ingredientName: ing.name,
          quantity: qty,
          unit: ing.unit,
        );
      }).toList();

      final depleted = await ref.read(kitchenRepositoryProvider).cookDish(
            uid: user.uid,
            dish: widget.dish,
            mealType: widget.mealType,
            deductions: deductions,
          );

      if (!mounted) return;
      final extra = depleted.isNotEmpty
          ? ' Added ${depleted.join(', ')} to shopping list.'
          : '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Cooked ${widget.dish.name}! Pantry updated.$extra'),
        ),
      );
      Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _finishing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pantry = ref.watch(pantryItemsProvider).value ?? const <PantryItem>[];
    final dish = widget.dish;
    final strings = ref.watch(appStringsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Hero(
              tag: 'cook_hero_${dish.id}',
              child: DishPhoto(
                dish: dish,
                width: 34,
                height: 34,
                borderRadius: 9,
                fallbackBackgroundColor: AppTheme.coralTint,
                fallbackIconColor: AppTheme.coral,
                fallbackIconSize: 16,
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                dish.name,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        children: [
          Soft3DSurface(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      _listening
                          ? Icons.mic_rounded
                          : Icons.record_voice_over_outlined,
                      color: AppTheme.coral,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        strings.t('voice_guide'),
                        style: theme.textTheme.titleMedium,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Speak current step',
                      onPressed: _speakCurrentStep,
                      icon: const Icon(Icons.volume_up_rounded),
                    ),
                    FilledButton.icon(
                      onPressed: _toggleVoiceListen,
                      style: FilledButton.styleFrom(
                        backgroundColor:
                            _listening ? AppTheme.coral : AppTheme.charcoal,
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      icon: Icon(
                        _listening ? Icons.stop_rounded : Icons.mic_rounded,
                        size: 18,
                      ),
                      label: Text(_listening ? 'Stop' : 'Speak'),
                    ),
                  ],
                ),
                if (_voiceStatus != null) ...[
                  const SizedBox(height: 8),
                  Text(_voiceStatus!, style: theme.textTheme.bodySmall),
                ] else ...[
                  const SizedBox(height: 4),
                  Text(
                    'Say "next step", "repeat", "start timer", or ask any question.',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          Soft3DSurface(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.timer_outlined, color: AppTheme.coral),
                    const SizedBox(width: 8),
                    Text('Cooking timer', style: theme.textTheme.titleMedium),
                    const Spacer(),
                    Text(
                      _formatTimer(_remainingSeconds),
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: _timerRunning ? AppTheme.coral : AppTheme.ink,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final mins in [1, 3, 5, 10])
                      ActionChip(
                        label: Text('${mins}m'),
                        backgroundColor: AppTheme.canvas,
                        onPressed: () => _startTimer(mins),
                      ),
                    if (_remainingSeconds > 0) ...[
                      ActionChip(
                        label: Text(_timerRunning ? 'Pause' : 'Resume'),
                        backgroundColor: AppTheme.coralTint,
                        onPressed: _togglePause,
                      ),
                      ActionChip(
                        label: const Text('Reset'),
                        onPressed: _resetTimer,
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text('Ingredients', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Soft3DSurface(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                for (var i = 0; i < dish.ingredients.length; i++) ...[
                  if (i > 0) const Divider(),
                  Builder(
                    builder: (context) {
                      final ing = dish.ingredients[i];
                      final inPantry = pantry.any(
                        (p) =>
                            p.quantity > 0 &&
                            p.expiryStatus() != ExpiryStatus.expired &&
                            IngredientMatcher.matches(p.name, ing.name),
                      );
                      return ListTile(
                        dense: true,
                        leading: Icon(
                          inPantry
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked_rounded,
                          color: inPantry ? AppTheme.herb : AppTheme.mutedInk,
                        ),
                        title: Text(ing.name),
                        trailing: Text(
                          '${ing.quantity} ${ing.unit}${ing.optional ? ' (opt)' : ''}',
                          style: theme.textTheme.bodySmall,
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text('Steps', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          if (dish.steps.isEmpty)
            Soft3DSurface(
              padding: const EdgeInsets.all(16),
              child: Text(
                'No step-by-step instructions added yet. Edit this dish to add steps.',
                style: theme.textTheme.bodySmall,
              ),
            )
          else
            ...List.generate(dish.steps.length, (i) {
              final done = _checkedSteps.contains(i);
              final isCurrent = i == _currentStep;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Soft3DSurface(
                  color: isCurrent ? AppTheme.coralTint : AppTheme.surface,
                  onTap: () {
                    setState(() {
                      _currentStep = i;
                      if (done) {
                        _checkedSteps.remove(i);
                      } else {
                        _checkedSteps.add(i);
                      }
                    });
                  },
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: done ? AppTheme.herb : AppTheme.coral,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: done
                            ? const Icon(
                                Icons.check_rounded,
                                size: 16,
                                color: Colors.white,
                              )
                            : Text(
                                '${i + 1}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          dish.steps[i],
                          style: theme.textTheme.bodyMedium?.copyWith(
                            decoration:
                                done ? TextDecoration.lineThrough : null,
                            color: done ? AppTheme.mutedInk : AppTheme.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
          child: FilledButton(
            onPressed: _finishing ? null : _confirmAndDeductPantry,
            child: _finishing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('Finish cooking & update pantry'),
          ),
        ),
      ),
    );
  }
}
