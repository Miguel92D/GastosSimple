import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../core/i18n/app_locale_controller.dart';
import '../../../core/notifiers/transaction_notifier.dart';
import '../../../core/ui/app_colors.dart';
import '../../../core/ui/app_drawer.dart';
import '../../../core/ui/app_gradients.dart';
import '../../../core/ui/app_icons.dart';
import '../../../core/ui/app_spacing.dart';
import '../../../core/ui/app_text_styles.dart';
import '../../../core/ui/glass_card.dart';
import '../../../core/ui/layout/app_scaffold.dart';
import '../../../core/ui/widgets/app_challenge_square.dart';
import '../../../core/ui/widgets/app_list_row.dart';
import '../../../core/ui/widgets/app_pill.dart';
import '../../../core/ui/widgets/app_progress_bar.dart';
import '../../../core/ui/widgets/app_section_title.dart';
import '../../../core/ui/widgets/app_sheet.dart';
import '../../../core/ui/widgets/gradient_button.dart';
import '../../../core/utils/currency_helper.dart';
import '../../../core/utils/money.dart';
import '../../../services/notification_service.dart';
import '../controllers/challenge_controller.dart';
import '../models/savings_challenge.dart';

/// Reto 365 de ahorro (D-039).
class ChallengeScreen extends StatefulWidget {
  const ChallengeScreen({super.key});

  @override
  State<ChallengeScreen> createState() => _ChallengeScreenState();
}

class _ChallengeScreenState extends State<ChallengeScreen> {
  final _controller = ChallengeController.instance;

  @override
  void initState() {
    super.initState();
    // El saldo del mes cambia si se agrega un movimiento o se restaura.
    TransactionNotifier.instance.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    TransactionNotifier.instance.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() => _guard(_controller.load);

  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      debugPrint('Reto: $e');
      _showMessage('challenge_error');
    }
  }

  void _showMessage(
    String key, {
    Map<String, String>? params,
    SnackBarAction? action,
  }) {
    if (!mounted) return;
    final l10n = context.read<AppLocaleController>();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(l10n.text(key, params)),
          duration: const Duration(seconds: 4),
          persist: false,
          action: action,
        ),
      );
  }

  Future<void> _saveToday() => _guard(() async {
    HapticFeedback.mediumImpact();
    final square = await _controller.saveToday();
    if (square == null || !mounted) return;
    _showMessage(
      _controller.registerSavings
          ? 'challenge_saved_registered'
          : 'challenge_saved',
      params: {'n': '$square'},
      action: _undoAction(),
    );
  });

  SnackBarAction _undoAction() => SnackBarAction(
    label: context.read<AppLocaleController>().text('undo'),
    onPressed: _undo,
  );

  Future<void> _undo() => _guard(() async {
    await _controller.undo();
    _showMessage('challenge_undone');
  });

  Future<void> _toggle(int square) => _guard(() async {
    HapticFeedback.selectionClick();
    final done = await _controller.toggle(square);
    if (!mounted) return;
    _showMessage(
      done ? 'challenge_marked_today' : 'challenge_unmarked',
      params: {'n': '$square'},
      action: done
          ? SnackBarAction(
              label: context.read<AppLocaleController>().text(
                'challenge_change_date',
              ),
              onPressed: () => _changeMarkDate(square),
            )
          : _undoAction(),
    );
  });

  Future<void> _changeMarkDate(int square) async {
    final date = await _pickDate(_controller.now, last: _controller.now);
    if (date == null) return;
    await _guard(() => _controller.changeMarkDate(square, date));
  }

  Future<DateTime?> _pickDate(DateTime initial, {required DateTime last}) =>
      showDatePicker(
        context: context,
        initialDate: initial,
        firstDate: DateTime(2020),
        lastDate: last,
      );

  void _openSettings() {
    AppSheet.show<void>(
      context,
      builder: (_) => _ChallengeSettings(
        controller: _controller,
        guard: _guard,
        pickDate: _pickDate,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<AppLocaleController>();
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final challenge = _controller.challenge;
        return AppScaffold(
          title: l10n.text('challenge_title'),
          drawer: const AppDrawer(),
          actions: [
            IconButton(
              tooltip: l10n.text('undo'),
              icon: const Icon(AppIcons.undo),
              onPressed: _controller.canUndo ? _undo : null,
            ),
            IconButton(
              tooltip: l10n.text('challenge_settings'),
              icon: const Icon(AppIcons.filter),
              onPressed: challenge == null ? null : _openSettings,
            ),
          ],
          body: challenge == null
              ? const Center(child: CircularProgressIndicator())
              : _buildContent(context, l10n, challenge),
        );
      },
    );
  }

  Widget _buildContent(
    BuildContext context,
    AppLocaleController l10n,
    SavingsChallenge c,
  ) {
    final today = c.todaySquare;
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screen,
            AppSpacing.xl,
            AppSpacing.screen,
            0,
          ),
          sliver: SliverList.list(
            children: [
              _TodayCard(controller: _controller, onSave: _saveToday),
              const SizedBox(height: AppSpacing.md),
              _ProgressCard(challenge: c, now: _controller.now),
              const SizedBox(height: AppSpacing.sm),
              AppSectionTitle(l10n.text('challenge_grid_title')),
            ],
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.screen,
            0,
            AppSpacing.screen,
            AppScaffold.bottomClearance(context), // P-23
          ),
          sliver: SliverGrid.builder(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: AppChallengeSquare.maxWidth,
              mainAxisExtent: AppChallengeSquare.height,
              mainAxisSpacing: AppSpacing.sm,
              crossAxisSpacing: AppSpacing.sm,
            ),
            itemCount: SavingsChallenge.squares,
            itemBuilder: (context, i) {
              final n = i + 1;
              return AppChallengeSquare(
                number: n,
                amount: CurrencyHelper.format(c.amountOf(n), context),
                done: c.isDone(n),
                today: n == today,
                onTap: () => _toggle(n),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// "Hoy te toca": monto, cuál es, cuál sigue y cuánto queda este mes.
class _TodayCard extends StatelessWidget {
  final ChallengeController controller;
  final VoidCallback onSave;

  const _TodayCard({required this.controller, required this.onSave});

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<AppLocaleController>();
    final c = controller.challenge!;
    final square = c.todaySquare;
    final savedToday = c.savedOn(controller.now);

    if (square == null) {
      return GlassCard(
        glowColor: AppColors.primaryPurple.withValues(alpha: 0.12),
        child: Column(
          children: [
            Text(
              l10n.text('challenge_complete_title'),
              style: AppTextStyles.headline,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              l10n.text('challenge_complete_body', {
                'v': CurrencyHelper.formatPrivate(c.total, context),
              }),
              style: AppTextStyles.bodyMain,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    final amount = c.amountOf(square);
    final left = Money.round(controller.monthBalance - amount);
    final enough = Money.toCents(left) >= 0;
    final following = c.followingSquare;

    return GlassCard(
      glowColor: AppColors.primaryPurple.withValues(alpha: 0.12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (savedToday) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: AppPill(
                label: l10n.text('challenge_saved_today'),
                icon: AppIcons.done,
                selected: true,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          AppSectionTitle(
            l10n.text(savedToday ? 'challenge_next' : 'challenge_today'),
            spaceAbove: false,
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              CurrencyHelper.format(amount, context),
              style: AppTextStyles.balanceAmount,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            following == null
                ? l10n.text('challenge_square_last', {'n': '$square'})
                : l10n.text('challenge_square_info', {
                    'n': '$square',
                    'next': '$following',
                    'v': CurrencyHelper.format(c.amountOf(following), context),
                  }),
            style: AppTextStyles.bodyMain,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            l10n.text(enough ? 'challenge_available' : 'challenge_not_enough', {
              'v': CurrencyHelper.formatPrivate(
                enough ? left : controller.monthBalance,
                context,
              ),
            }),
            style: AppTextStyles.bodySmall,
          ),
          const SizedBox(height: AppSpacing.md),
          GradientButton(
            text: l10n.text('challenge_save_button'),
            onPressed: onSave,
          ),
          AppListRow.setting(
            icon: AppIcons.goals,
            title: l10n.text('challenge_register'),
            subtitle: l10n.text('challenge_register_subtitle'),
            trailing: Switch(
              value: controller.registerSavings,
              onChanged: controller.setRegisterSavings,
            ),
            onTap: () =>
                controller.setRegisterSavings(!controller.registerSavings),
          ),
        ],
      ),
    );
  }
}

/// Barra, ritmo y los cuatro números.
class _ProgressCard extends StatelessWidget {
  final SavingsChallenge challenge;
  final DateTime now;

  const _ProgressCard({required this.challenge, required this.now});

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<AppLocaleController>();
    final pace = challenge.pace(now);
    final paceKey = challenge.isComplete
        ? 'challenge_pace_done'
        : pace > 0
        ? 'challenge_pace_ahead'
        : pace < 0
        ? 'challenge_pace_behind'
        : 'challenge_pace_on_track';

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.text(paceKey, {'n': '${pace.abs()}'}),
            style: AppTextStyles.cardTitle,
          ),
          const SizedBox(height: AppSpacing.md),
          AppProgressBar.gradient(
            value: challenge.progress,
            gradient: AppGradients.progressGradient,
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              _Stat(
                label: l10n.text('challenge_stat_saved'),
                value: CurrencyHelper.formatPrivate(challenge.saved, context),
              ),
              const SizedBox(width: AppSpacing.md),
              _Stat(
                label: l10n.text('challenge_stat_remaining'),
                value: CurrencyHelper.formatPrivate(
                  challenge.remaining,
                  context,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              _Stat(
                label: l10n.text('challenge_stat_done'),
                value: '${challenge.doneCount} / ${SavingsChallenge.squares}',
              ),
              const SizedBox(width: AppSpacing.md),
              _Stat(
                label: l10n.text('challenge_stat_average'),
                value: CurrencyHelper.format(
                  challenge.dailyAverage(now),
                  context,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            l10n.text('challenge_end_date', {
              'd': _formatDate(l10n, challenge.endDate),
            }),
            style: AppTextStyles.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final String value;

  const _Stat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.labelSmall,
          ),
          const SizedBox(height: AppSpacing.xs),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, maxLines: 1, style: AppTextStyles.titleSmall),
          ),
        ],
      ),
    );
  }
}

String _formatDate(AppLocaleController l10n, DateTime date) =>
    DateFormat('d MMM, yyyy', l10n.locale).format(date);

/// Ajustes del reto: escala, fecha de inicio y recordatorio.
class _ChallengeSettings extends StatefulWidget {
  final ChallengeController controller;
  final Future<void> Function(Future<void> Function()) guard;
  final Future<DateTime?> Function(DateTime initial, {required DateTime last})
  pickDate;

  const _ChallengeSettings({
    required this.controller,
    required this.guard,
    required this.pickDate,
  });

  @override
  State<_ChallengeSettings> createState() => _ChallengeSettingsState();
}

class _ChallengeSettingsState extends State<_ChallengeSettings> {
  bool _reminderEnabled = false;
  bool _permissionDenied = false;
  TimeOfDay _reminderTime = const TimeOfDay(
    hour: NotificationService.challengeDefaultHour,
    minute: 0,
  );

  @override
  void initState() {
    super.initState();
    _loadReminder();
  }

  Future<void> _loadReminder() async {
    final s = await NotificationService.instance.getChallengeReminder();
    if (!mounted) return;
    setState(() {
      _reminderEnabled = s.enabled;
      _reminderTime = TimeOfDay(hour: s.hour, minute: s.minute);
    });
  }

  Future<void> _pickStart(DateTime current) async {
    final now = widget.controller.now;
    final date = await widget.pickDate(
      current,
      last: DateTime(now.year + 1, now.month, now.day),
    );
    if (date == null) return;
    await widget.guard(() => widget.controller.setStartDate(date));
  }

  Future<void> _toggleReminder(bool value) async {
    // Se mueve al instante; si se niega el permiso vuelve atrás (P-25).
    setState(() {
      _reminderEnabled = value;
      _permissionDenied = false;
    });
    await widget.guard(() async {
      final ok = await widget.controller.setReminderEnabled(value);
      if (ok || !mounted) return;
      setState(() {
        _reminderEnabled = !value;
        _permissionDenied = true;
      });
    });
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _reminderTime,
    );
    if (picked == null || !mounted) return;
    setState(() => _reminderTime = picked);
    await widget.guard(
      () => widget.controller.setReminderTime(picked.hour, picked.minute),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<AppLocaleController>();
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final c = widget.controller.challenge!;
        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(child: AppSheetTitle(l10n.text('challenge_settings'))),
              AppSectionTitle(l10n.text('challenge_scale'), spaceAbove: false),
              Wrap(
                spacing: AppSpacing.sm,
                children: [
                  for (final s in SavingsChallenge.scales)
                    AppPill(
                      label: CurrencyHelper.format(s.toDouble(), context),
                      selected: c.scale == s,
                      onTap: () =>
                          widget.guard(() => widget.controller.setScale(s)),
                    ),
                ],
              ),
              Text(
                l10n.text('challenge_scale_info', {
                  'min': CurrencyHelper.format(c.amountOf(1), context),
                  'max': CurrencyHelper.format(
                    c.amountOf(SavingsChallenge.squares),
                    context,
                  ),
                  'total': CurrencyHelper.format(c.total, context),
                }),
                style: AppTextStyles.bodySmall,
              ),
              const SizedBox(height: AppSpacing.md),
              AppListRow.setting(
                icon: AppIcons.pickDate,
                title: l10n.text('challenge_start_date'),
                subtitle: _formatDate(l10n, c.startDate),
                onTap: () => _pickStart(c.startDate),
              ),
              AppListRow.setting(
                icon: AppIcons.reminder,
                title: l10n.text('challenge_reminder'),
                subtitle: l10n.text(
                  _permissionDenied
                      ? 'reminder_permission_denied'
                      : 'challenge_reminder_subtitle',
                ),
                trailing: Switch(
                  value: _reminderEnabled,
                  onChanged: _toggleReminder,
                ),
                onTap: () => _toggleReminder(!_reminderEnabled),
              ),
              if (_reminderEnabled)
                AppListRow.setting(
                  icon: AppIcons.time,
                  title: l10n.text('reminder_time'),
                  subtitle: _reminderTime.format(context),
                  onTap: _pickTime,
                ),
            ],
          ),
        );
      },
    );
  }
}
