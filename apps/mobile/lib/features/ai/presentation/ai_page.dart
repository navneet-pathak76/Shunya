import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/ai/ai_gateway.dart';
import '../../../core/services/ai/sunya_ai_settings.dart';
import '../../../core/services/ai/adaptive_health_engine.dart';
import '../../../core/services/ai/health_context_builder.dart';
import '../../../core/settings/sunya_settings.dart';
import '../../../core/theme/sunya_theme.dart';
import '../../../core/widgets/sunya_glass.dart';
import '../../../core/widgets/sunya_logo.dart';
import '../../health_connect/presentation/health_connect_page.dart';
import '../../body/presentation/body_controller.dart';
import '../../hydration/presentation/hydration_controller.dart';
import '../../nutrition/presentation/nutrition_controller.dart';
import '../../sleep/presentation/sleep_controller.dart';

class AiPage extends ConsumerStatefulWidget {
  const AiPage({super.key});
  @override ConsumerState<AiPage> createState() => _AiPageState();
}

class _AiPageState extends ConsumerState<AiPage> {
  final input = TextEditingController();
  final messages = <String>[];
  bool loading = false;

  Future<void> ask() async {
    final q = input.text.trim();
    if (q.isEmpty || loading) return;
    final consent = await showDialog<bool>(context: context, builder: (context) => AlertDialog(title: const Text('Share health context?'), content: const Text('Your question and tracked health context will be sent to the selected remote AI provider. Continue only if you agree.'), actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Continue'))]));
    if (consent != true || !mounted || loading) return;
    input.clear();
    setState(() { messages.add('You: ' + q); loading = true; });

    try {
    final settings = ref.read(sunyaSettingsProvider);
    final selected = SunyaAiProvider.values.firstWhere(
      (p) => p.name == settings.aiProvider,
      orElse: () => SunyaAiProvider.sunya,
    );

    if (selected == SunyaAiProvider.sunya && !settings.sunyaAccess) {
      setState(() {
        messages.add('SUNYA AI requires its 7-day free trial or premium access. Start the trial below, or choose ChatGPT, Gemini or Claude.');
        loading = false;
      });
      return;
    }

    final body = ref.read(bodyProvider);
    final hyd = ref.read(hydrationProvider);
    final nut = ref.read(nutritionProvider);
    final sleep = ref.read(sleepProvider);
    final health = await ref.read(healthSnapshotProvider.future);
    final dob = body.profile?.dateOfBirth;
    final age = dob == null ? null : (DateTime.now().difference(dob).inDays / 365.25).floor();

    final healthContext = SunyaHealthContextBuilder.build(
      body: body,
      hydration: hyd,
      nutrition: nut,
      sleep: sleep,
      health: health,
      name: '',
      goal: settings.goal,
    );

    final plan = AdaptiveHealthEngine.build(
      HealthProfileInput(
        weightKg: body.weightKg,
        heightCm: body.heightCm,
        ageYears: age,
        sex: body.profile?.biologicalSex,
        hydrationMl: hyd.consumedMl,
        proteinConsumed: nut.protein,
        sleepHours: sleep.latest?.hours,
        dailySteps: health.steps,
      ),
    );

    final context = {
      'profile': healthContext['user'],
      'health': healthContext,
      'derivedPlan': {
        'recovery': plan.recoveryScore,
        'priority': plan.priority,
        'caloriesTarget': plan.calorieTarget,
        'proteinTarget': plan.proteinTarget,
        'waterTargetMl': plan.waterTargetMl,
        'trainingMode': plan.trainingMode,
        'actions': plan.actions,
      },
    };

    final remote = await SunyaAiGateway().chat(
      message: q,
      provider: selected.name,
      context: context,
    );
    final answer = remote ?? 'No remote AI response was received.';

    if (mounted) setState(() { messages.add(answer); });
    } catch (e) {
      if (mounted) setState(() { messages.add('AI unavailable: ' + (e is StateError ? e.message.toString() : 'Could not prepare or send your request.')); });
    } finally {
      if (mounted) setState(() { loading = false; });
    }
  }

  Future<void> startTrial() async {
    final current = ref.read(sunyaSettingsProvider);
    await ref.read(sunyaSettingsProvider.notifier).update(
      current.copyWith(
        aiProvider: SunyaAiProvider.sunya.name,
        sunyaTrialStartedAt: current.sunyaTrialStartedAt ?? DateTime.now(),
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(sunyaSettingsProvider);
    final provider = SunyaAiProvider.values.firstWhere(
      (p) => p.name == settings.aiProvider,
      orElse: () => SunyaAiProvider.sunya,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('SUNYA AI'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: Chip(
              avatar: const Icon(Icons.auto_awesome, size: 16),
              label: Text(provider.label),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          const SunyaLogo(size: 90, showWordmark: true),
          const SizedBox(height: 24),
          Text('Your personal intelligence layer', style: Theme.of(context).textTheme.displaySmall),
          const SizedBox(height: 8),
          const Text('SUNYA combines imported health signals and every data point you enter. It builds your baseline and sends the same structured context to the AI provider you choose.'),
          const SizedBox(height: 18),
          _providerSelector(settings, provider),
          const SizedBox(height: 14),
          const SunyaGlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('How SUNYA analyzes you', style: TextStyle(fontWeight: FontWeight.w700)),
                SizedBox(height: 8),
                Text('1. Import or enter data.  2. Normalize units and sources.  3. Compare history with your own baseline.  4. Identify supported relationships.  5. Generate personalized actions and explain the evidence.'),
              ],
            ),
          ),
          if (!settings.sunyaAccess)
            SunyaGlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('SUNYA AI Premium', style: TextStyle(color: SunyaTheme.gold, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  const Text('Start with a 7-day free trial. Premium is planned at ₹99/month, with deeper cross-domain analysis, personalized plans and the SUNYA model.'),
                  const SizedBox(height: 14),
                  SunyaPrimaryButton(label: 'Start 7-day free trial', icon: Icons.auto_awesome, onPressed: startTrial),
                  const SizedBox(height: 10),
                  SunyaPrimaryButton(
                    label: 'Subscribe ₹99/month',
                    icon: Icons.workspace_premium_outlined,
                    onPressed: null,
                  ),
                ],
              ),
            ),
          const SizedBox(height: 18),
          if (messages.isEmpty)
            const SunyaGlassCard(child: Text('Ask: “Analyze my body, sleep, nutrition, hydration and activity together. What should I change today?”')),
          ...messages.map((m) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SunyaGlassCard(child: Text(m)),
          )),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: input,
                  onSubmitted: loading ? null : (_) => ask(),
                  decoration: const InputDecoration(
                    hintText: 'Ask your health intelligence…',
                    prefixIcon: Icon(Icons.chat_bubble_outline),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: loading ? null : ask,
                icon: loading ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.arrow_upward_rounded),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _providerSelector(SunyaSettings settings, SunyaAiProvider provider) {
    return SunyaGlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('AI provider', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: SunyaAiProvider.values.map((item) {
              final selected = item == provider;
              final locked = item == SunyaAiProvider.sunya && !settings.sunyaAccess;
              return ChoiceChip(
                selected: selected,
                label: Text(item.label),
                avatar: Icon(item == SunyaAiProvider.sunya ? Icons.auto_awesome : Icons.psychology_outlined, size: 17),
                onSelected: loading ? null : (_) async {
                  if (locked) return;
                  await ref.read(sunyaSettingsProvider.notifier).update(
                    ref.read(sunyaSettingsProvider).copyWith(aiProvider: item.name),
                  );
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 10),
          Text(
            provider == SunyaAiProvider.sunya && settings.sunyaAccess
                ? (settings.sunyaPremium
                    ? 'SUNYA AI Premium active.'
                    : 'SUNYA AI trial active — ' + (7 - DateTime.now().difference(settings.sunyaTrialStartedAt!).inDays).toString() + ' days remaining.')
                : 'ChatGPT, Gemini and Claude are available as external AI providers.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  @override
  void dispose() { input.dispose(); super.dispose(); }
}
