import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/app_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/soft_3d_card.dart';

class KitchenAssistantScreen extends ConsumerStatefulWidget {
  const KitchenAssistantScreen({super.key});

  @override
  ConsumerState<KitchenAssistantScreen> createState() =>
      _KitchenAssistantScreenState();
}

class _KitchenAssistantScreenState
    extends ConsumerState<KitchenAssistantScreen> {
  final TextEditingController _inputCtrl = TextEditingController();
  final List<Map<String, String>> _messages = [];
  bool _sending = false;

  static const List<String> _quickPrompts = [
    'What can I make in 15 minutes?',
    'Use items expiring soon',
    'Quick high-protein meal from my pantry',
    'What groceries am I running low on?',
  ];

  @override
  void dispose() {
    _inputCtrl.dispose();
    super.dispose();
  }

  Future<void> _send(String text) async {
    final question = text.trim();
    if (question.isEmpty || _sending) return;

    final profile = ref.read(userProfileProvider).value;
    if (profile == null) return;
    final pantry = ref.read(pantryItemsProvider).value ?? const [];
    final dishes = ref.read(dishesProvider).value ?? const [];
    final lang = ref.read(appStringsProvider).lang.aiLanguageName;

    _inputCtrl.clear();
    setState(() {
      _messages.add({'role': 'user', 'content': question});
      _sending = true;
    });

    try {
      final reply = await ref
          .read(aiServiceProvider)
          .chatKitchenAssistant(
            question: question,
            profile: profile,
            pantry: pantry,
            dishes: dishes,
            history: _messages.take(_messages.length - 1).toList(),
            languageName: lang,
          );
      if (mounted) {
        setState(() {
          _messages.add({'role': 'assistant', 'content': reply});
          _sending = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _messages.add({'role': 'assistant', 'content': e.toString()});
          _sending = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final strings = ref.watch(appStringsProvider);

    return Scaffold(
      appBar: AppBar(title: Text(strings.t('kitchen_assistant'))),
      body: Column(
        children: [
          if (_messages.isEmpty)
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Soft3DSurface(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.chat_bubble_outline_rounded,
                              color: AppTheme.coral,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Ask CookCue anything',
                              style: theme.textTheme.titleLarge,
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Answers are grounded in your pantry stock, expiring items, diet, and usual dishes.',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text('Try asking', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _quickPrompts
                        .map(
                          (q) => ActionChip(
                            label: Text(q),
                            backgroundColor: AppTheme.surface,
                            onPressed: () => _send(q),
                          ),
                        )
                        .toList(),
                  ),
                ],
              ),
            )
          else
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                itemCount: _messages.length + (_sending ? 1 : 0),
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  if (_sending && index == _messages.length) {
                    return const Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: EdgeInsets.all(12),
                        child: CircularProgressIndicator(color: AppTheme.coral),
                      ),
                    );
                  }
                  final msg = _messages[index];
                  final isUser = msg['role'] == 'user';
                  return Align(
                    alignment:
                        isUser ? Alignment.centerRight : Alignment.centerLeft,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.of(context).size.width * 0.8,
                      ),
                      child: Soft3DSurface(
                        color: isUser ? AppTheme.charcoal : AppTheme.surface,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Text(
                          msg['content'] ?? '',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: isUser ? Colors.white : AppTheme.ink,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Soft3DSurface(
                      borderRadius: 22,
                      child: TextField(
                        controller: _inputCtrl,
                        textInputAction: TextInputAction.send,
                        onSubmitted: _send,
                        decoration: const InputDecoration(
                          hintText: 'Ask what to cook...',
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Soft3DSurface(
                    color: AppTheme.charcoal,
                    borderRadius: 20,
                    onTap: _sending ? null : () => _send(_inputCtrl.text),
                    child: const SizedBox(
                      width: 48,
                      height: 48,
                      child: Icon(Icons.send_rounded, color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
