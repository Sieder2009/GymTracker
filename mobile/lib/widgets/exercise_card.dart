import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/constants.dart';
import '../data/duration_format.dart';
import '../data/exercise_gif_lookup.dart' show normalizeExerciseName;
import '../data/exercise_muscle_map.dart';
import '../l10n/app_localizations.dart';
import '../models/exercise.dart';
import '../models/exercise_log_mode.dart';
import '../models/exercise_template.dart';
import '../models/muscle_group.dart';
import '../state/custom_exercises_provider.dart';
import '../state/exercise_database_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_radii.dart';
import 'detailed_body_diagram.dart';

/// The picture at the start of a card, the same size as on the Exercises
/// tab's rows.
const double _kPictureSize = 52;

/// The load shown after the sets summary -- weight/BW for Reps (driven by
/// [Exercise.currentWeight]'s history-derived value) or the added weight for
/// Timed. Null where it would only repeat the summary: a Timed hold without
/// added weight already shows its time there, and Cardio its speed.
///
/// Timed deliberately reads the added weight from the exercise's own LIVE
/// set config (`sets.first.w`) rather than [Exercise.currentWeight] -- that
/// getter is mode-unaware (it just returns whichever history entry was logged
/// last, in whatever mode that was), so right after a Reps→Timed flip it
/// would still show the stale Reps working weight as if it were added weight.
String? _loadLabel(AppLocalizations t, Exercise exercise) {
  switch (exercise.logMode) {
    case ExerciseLogMode.reps:
      final weight = exercise.currentWeight;
      return weight > 0 ? '${fmt1(weight)} kg' : t.labelBodyweightAbbr;
    case ExerciseLogMode.timed:
      final weight = exercise.sets.isNotEmpty ? exercise.sets.first.w : 0.0;
      return weight > 0 ? '${fmt1(weight)} kg' : null;
    case ExerciseLogMode.cardio:
      return null;
  }
}

/// A single exercise's card in the Training screen's day list -- a picture of
/// what it trains, name, target sets×reps with the load, and a technique
/// note. Sets are logged and weight is adjusted exclusively in the exercise
/// detail screen (tap to open); this card is read-only, deliberately without
/// a per-set confirm button or its own weight steppers.
///
/// The plan-level actions share one trailing ⋮ menu, and each entry only
/// appears when the caller passes its callback. [onToggleSuperset] chains
/// this exercise with the very next one in the same list into a superset (see
/// `data/superset_steps.dart`) -- the caller only passes it for a card that
/// isn't the list's last, since there's nothing to link to otherwise.
class ExerciseCard extends StatelessWidget {
  const ExerciseCard({
    super.key,
    required this.exercise,
    required this.onTapName,
    this.onDelete,
    this.onToggleSuperset,
    this.onMoveToDay,
  });

  final Exercise exercise;
  final VoidCallback onTapName;
  final VoidCallback? onDelete;
  final VoidCallback? onToggleSuperset;

  /// Moves the exercise to another day of its plan (move_exercise_sheet.dart).
  final VoidCallback? onMoveToDay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final t = AppLocalizations.of(context)!;
    final summary = exerciseSetsSummaryLabel(t, exercise);
    final load = _loadLabel(t, exercise);
    final detailStyle = TextStyle(color: colors.mut, fontSize: 12.5);
    final hasMenu = onToggleSuperset != null || onMoveToDay != null || onDelete != null;
    // On desktop the reorderable list lays its drag handle over the card's
    // right edge, so the menu button has to sit further in.
    final dragHandle = switch (theme.platform) {
      TargetPlatform.linux || TargetPlatform.macOS || TargetPlatform.windows => true,
      _ => false,
    };
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadii.lg),
        onTap: onTapName,
        child: Padding(
          padding: EdgeInsets.fromLTRB(12, 12, dragHandle ? 40 : (hasMenu ? 4 : 12), 12),
          child: Row(
            children: [
              _Picture(exercise: exercise),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      exercise.name,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.headlineMedium?.copyWith(fontSize: 15),
                    ),
                    if (summary.isNotEmpty || load != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(text: summary),
                              if (summary.isNotEmpty && load != null) const TextSpan(text: ' · '),
                              if (load != null)
                                TextSpan(
                                  text: load,
                                  style: TextStyle(color: colors.txt, fontWeight: FontWeight.w700),
                                ),
                            ],
                          ),
                          style: detailStyle,
                        ),
                      ),
                    if (exercise.note.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(exercise.note, style: detailStyle),
                      ),
                    if (exercise.supersetWithNext)
                      _Tag(
                        icon: Icons.link_rounded,
                        label: t.labelSupersetWithNext,
                        color: colors.accent,
                      ),
                    if (exercise.unilateral)
                      _Tag(
                        icon: Icons.swap_horiz_rounded,
                        label: t.labelUnilateralTag,
                        color: colors.mut,
                      ),
                  ],
                ),
              ),
              if (hasMenu) _menu(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _menu(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final t = AppLocalizations.of(context)!;
    return PopupMenuButton<VoidCallback>(
      icon: const Icon(Icons.more_vert_rounded, size: 20),
      style: IconButton.styleFrom(
        backgroundColor: Colors.transparent,
        foregroundColor: colors.mut,
      ),
      // Wide enough for the superset label next to its check mark.
      constraints: const BoxConstraints(minWidth: 300, maxWidth: 320),
      onSelected: (action) => action(),
      itemBuilder: (context) => [
        if (onToggleSuperset case final toggle?)
          _menuItem(
            toggle,
            Icons.link_rounded,
            t.labelSupersetWithNext,
            checked: exercise.supersetWithNext,
          ),
        if (onMoveToDay case final move?)
          _menuItem(move, Icons.drive_file_move_outline, t.actionMoveToAnotherDay),
        if (onDelete case final delete?)
          // Red like the confirmation that follows; the theme's `error` is
          // the warning yellow.
          _menuItem(delete, Icons.delete_outline, t.actionDelete, color: Colors.red),
      ],
    );
  }

  /// The same icon-and-label row as the screen's own ⋮ menu.
  PopupMenuItem<VoidCallback> _menuItem(
    VoidCallback action,
    IconData icon,
    String label, {
    Color? color,
    bool checked = false,
  }) {
    return PopupMenuItem(
      value: action,
      child: ListTile(
        leading: Icon(icon, color: color),
        title: Text(label, style: TextStyle(color: color)),
        trailing: checked ? const Icon(Icons.check_rounded) : null,
        contentPadding: EdgeInsets.zero,
      ),
    );
  }
}

/// What the exercise trains, painted on a half body -- from the muscles set
/// on the entry itself, else those of the exercise it is named after. When
/// neither is known it is an icon tile of the same size, so names stay
/// aligned.
class _Picture extends StatelessWidget {
  const _Picture({required this.exercise});

  final Exercise exercise;

  Map<MuscleGroup, double> _activation(BuildContext context) {
    final muscles = MuscleGroup.values.asNameMap();
    final own = {
      for (final MapEntry(:key, :value) in exercise.muscleActivation.entries)
        if (muscles[key] case final muscle?) muscle: value,
    };
    if (own.isNotEmpty) return own;

    // A plan entry is linked to its custom or database exercise by name only.
    final custom = context.watch<CustomExercisesProvider>();
    final database = context.watch<ExerciseDatabaseProvider>();
    final key = normalizeExerciseName(exercise.name);
    ExerciseTemplate? template;
    for (final t in custom.templates) {
      if (normalizeExerciseName(t.name) == key) template = t;
    }
    template ??= database.byName(exercise.name);
    if (template == null) return const {};
    return custom.activationFor(template.id) ?? muscleActivationForExercise(template);
  }

  @override
  Widget build(BuildContext context) {
    final activation = _activation(context);
    if (activation.isNotEmpty) {
      return MuscleThumbnail(activation: activation, size: _kPictureSize);
    }
    final colors = Theme.of(context).extension<AppColors>()!;
    return Container(
      width: _kPictureSize,
      height: _kPictureSize,
      decoration: BoxDecoration(
        color: colors.card2,
        borderRadius: BorderRadius.circular(AppRadii.sm),
      ),
      child: Icon(
        exercise.logMode == ExerciseLogMode.cardio
            ? Icons.directions_run_rounded
            : Icons.fitness_center_rounded,
        color: colors.mut,
        size: 24,
      ),
    );
  }
}

/// A small icon-and-label line under the sets, for supersets and unilateral
/// work.
class _Tag extends StatelessWidget {
  const _Tag({required this.icon, required this.label, required this.color});

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
