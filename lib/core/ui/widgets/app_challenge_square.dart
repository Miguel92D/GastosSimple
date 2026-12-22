import 'package:flutter/material.dart';
import '../app_colors.dart';
import '../app_icons.dart';
import '../app_radius.dart';
import '../app_spacing.dart';
import '../app_text_styles.dart';

/// Un cuadrito del Reto 365 (D-039). Alto fijo 56 y ancho según la grilla,
/// siempre de 44 o más para poder tocarlo.
///
/// - Tachado: violeta lleno, con la marca de listo.
/// - El de hoy: borde violeta y brillo.
/// - El resto: vidrio con borde.
///
/// Nunca verde ni rojo (ingreso y gasto) ni dorado (Pro).
class AppChallengeSquare extends StatelessWidget {
  static const double height = 56;

  /// Ancho máximo de una celda en la grilla (5 columnas en 360).
  static const double maxWidth = 64;

  final int number;
  final String amount;
  final bool done;
  final bool today;
  final VoidCallback? onTap;

  const AppChallengeSquare({
    super.key,
    required this.number,
    required this.amount,
    this.done = false,
    this.today = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      checked: done,
      selected: today,
      label: '$number, $amount',
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: height,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
          decoration: BoxDecoration(
            color: done ? AppColors.primaryPurple : AppColors.glassSurface,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(
              color: done || today
                  ? AppColors.primaryPurple
                  : AppColors.cardBorder,
              width: today ? 2 : 1,
            ),
            boxShadow: [
              if (today)
                const BoxShadow(color: AppColors.shadowPurple, blurRadius: 12),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                height: AppIconSize.small,
                child: done
                    ? const Icon(
                        AppIcons.done,
                        size: AppIconSize.small,
                        color: AppColors.textPrimary,
                      )
                    : Text('$number', style: AppTextStyles.badge),
              ),
              const SizedBox(height: AppSpacing.xs),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  amount,
                  maxLines: 1,
                  style: AppTextStyles.amountCard.copyWith(
                    color: done || today
                        ? AppColors.textPrimary
                        : AppColors.softText,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
