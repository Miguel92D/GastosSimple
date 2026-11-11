import 'package:gastos_simple/core/i18n/app_locale_controller.dart';
import 'package:gastos_simple/core/ui/app_spacing.dart';
import 'package:provider/provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../services/security_service.dart';
import '../../../core/ui/app_button.dart';
import '../../../core/ui/app_colors.dart';
import 'package:gastos_simple/core/ui/app_icons.dart';
import 'package:gastos_simple/core/ui/app_text_styles.dart';

class PinScreen extends StatefulWidget {
  final bool isVault;
  final bool isSetup;
  final VoidCallback? onSuccess;

  const PinScreen({
    super.key,
    this.isVault = false,
    this.isSetup = false,
    this.onSuccess,
  });

  @override
  State<PinScreen> createState() => _PinScreenState();
}

class _PinScreenState extends State<PinScreen> {
  String _pin = '';
  String _firstPin = '';
  bool _isConfirming = false;
  bool _isLoading = false;

  bool get _isAppLockPrompt => !widget.isSetup && !widget.isVault;

  /// Solo huella, sin PIN (D-035): el teclado no serviría, se muestra
  /// "Usar huella" (que también acepta el bloqueo del teléfono).
  bool get _isBiometricOnly =>
      _isAppLockPrompt && SecurityService.instance.isBiometricOnly;

  @override
  void initState() {
    super.initState();
    if (_isAppLockPrompt) {
      SecurityService.instance.setPinPromptVisible(true);
    }
    if (!widget.isSetup) {
      // Después del primer cuadro: _tryBiometric puede mostrar un aviso
      // (ScaffoldMessenger), y eso no se puede pedir dentro de initState.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _tryBiometric();
      });
    }
  }

  @override
  void dispose() {
    if (_isAppLockPrompt) {
      SecurityService.instance.setPinPromptVisible(false);
    }
    super.dispose();
  }

  Future<void> _tryBiometric() async {
    if (SecurityService.instance.isBiometricActive) {
      final l10n = context.read<AppLocaleController>();
      final messenger = ScaffoldMessenger.of(context);
      // Si el teléfono ya no tiene bloqueo no hay con qué comprobar: se
      // entra y se apaga la huella (D-035).
      if (_isBiometricOnly &&
          await SecurityService.instance.releaseIfPhoneHasNoLock()) {
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.text('biometric_off_no_lock'))),
        );
        if (mounted) _handleSuccess();
        return;
      }
      final success = await SecurityService.instance.authenticateBiometric(
        localizedReason: l10n.text('biometric_subtitle'),
      );
      if (success && mounted) {
        _handleSuccess();
      }
    }
  }

  void _onKeyPress(String digit) {
    if (_pin.length < 4) {
      setState(() {
        _pin += digit;
      });
      if (_pin.length == 4) {
        if (widget.isSetup) {
          _handleSetup();
        } else {
          _submitPin();
        }
      }
    }
  }

  void _onBackspace() {
    if (_pin.isNotEmpty) {
      setState(() {
        _pin = _pin.substring(0, _pin.length - 1);
      });
    }
  }

  Future<void> _handleSetup() async {
    if (!_isConfirming) {
      setState(() {
        _firstPin = _pin;
        _pin = '';
        _isConfirming = true;
      });
    } else {
      if (_pin == _firstPin) {
        if (widget.isVault) {
          await SecurityService.instance.setVaultPin(_pin);
        } else {
          await SecurityService.instance.setPin(_pin);
        }
        _handleSuccess();
      } else {
        final l10n = context.read<AppLocaleController>();
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l10n.text('pins_not_match'))));
        setState(() {
          _pin = '';
        });
      }
    }
  }

  Future<void> _submitPin() async {
    setState(() => _isLoading = true);
    final bool success;
    if (widget.isVault) {
      success = await SecurityService.instance.authenticateVaultPin(_pin);
    } else {
      success = await SecurityService.instance.authenticatePin(_pin);
    }
    if (!mounted) return;
    setState(() => _isLoading = false);

    if (success) {
      _handleSuccess();
    } else {
      final l10n = context.read<AppLocaleController>();
      final security = SecurityService.instance;
      final message = security.isLockedOut
          ? l10n.text('pin_locked_wait', {
              's': (security.lockRemaining.inMilliseconds / 1000)
                  .ceil()
                  .toString(),
            })
          : l10n.text('wrong_pin');
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
      setState(() {
        _pin = '';
      });
    }
  }

  void _handleSuccess() {
    if (widget.isVault) {
      SecurityService.instance.unlockVault();
    } else {
      SecurityService.instance.unlock();
    }

    if (widget.onSuccess != null) {
      widget.onSuccess!();
    } else {
      // Solo hacemos pop si hay una ruta previa en el Navigator.
      // Esto evita el "pantallazo negro" cuando el PinScreen es el widget raíz (InitialGuard).
      if (mounted && Navigator.of(context).canPop()) {
        Navigator.pop(context, true);
      }
    }
  }

  Widget _buildNumpadButton(String digit) {
    return InkWell(
      onTap: () => _onKeyPress(digit),
      customBorder: const CircleBorder(),
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Theme.of(context).primaryColor.withValues(alpha: 0.1),
        ),
        child: Text(digit, style: AppTextStyles.pinDigit),
      ),
    );
  }

  Widget _buildBiometricButton() {
    return IconButton(
      icon: Icon(
        AppIcons.fingerprint,
        size: 32,
        color: SecurityService.instance.isBiometricActive
            ? Theme.of(context).primaryColor
            : Colors.transparent,
      ),
      onPressed: SecurityService.instance.isBiometricActive
          ? _tryBiometric
          : null,
    );
  }

  Widget _buildBackspaceButton() {
    return IconButton(
      icon: const Icon(AppIcons.backspace, size: 24),
      onPressed: _onBackspace,
    );
  }

  String _getTitle(AppLocaleController l10n) {
    if (widget.isSetup) {
      if (_isConfirming) {
        return l10n.text('confirm_pin');
      }
      return widget.isVault ? l10n.text('set_vault_pin') : l10n.text('set_pin');
    }
    if (_isBiometricOnly) return l10n.text('unlock_biometric_title');
    return widget.isVault
        ? l10n.text('enter_vault_pin')
        : l10n.text('enter_pin');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<AppLocaleController>();

    // Con la app bloqueada, el botón "atrás" de Android no puede cerrar esta
    // pantalla: antes la sacaba y dejaba a la vista lo que había debajo, sin
    // pedir PIN ni huella. Ahora "atrás" sale de la app.
    return ListenableBuilder(
      listenable: SecurityService.instance,
      builder: (context, child) => PopScope(
        canPop: !_blocksBack,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) SystemNavigator.pop();
        },
        child: child!,
      ),
      child: _buildScreen(context, l10n),
    );
  }

  /// La app está bloqueada y esta pantalla es la que la tapa.
  bool get _blocksBack =>
      _isAppLockPrompt && !SecurityService.instance.isUnlocked;

  Widget _buildScreen(BuildContext context, AppLocaleController l10n) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: widget.isSetup || widget.isVault
            ? IconButton(
                icon: const Icon(AppIcons.close),
                onPressed: () => Navigator.pop(context),
              )
            : null,
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isSmallHeight = constraints.maxHeight < 500;
            final isLandscape = constraints.maxWidth > constraints.maxHeight;

            return SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: isLandscape ? AppSpacing.sm : AppSpacing.xl,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (!isSmallHeight) ...[
                        Icon(
                          widget.isVault
                              ? AppIcons.vault
                              : _isBiometricOnly
                              ? AppIcons.fingerprint
                              : AppIcons.pin,
                          size: 64,
                          color: Theme.of(context).primaryColor,
                        ),
                        const SizedBox(height: AppSpacing.lg),
                      ],
                      Text(
                        _getTitle(l10n),
                        style: AppTextStyles.titleSmall,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      if (_isBiometricOnly)
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 320),
                          child: AppButton(
                            label: l10n.text('use_biometric'),
                            onTap: _tryBiometric,
                            color: AppColors.primaryPurple,
                          ),
                        )
                      else ...[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(4, (index) {
                            return Container(
                              margin: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              width: 14,
                              height: 14,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: index < _pin.length
                                    ? Theme.of(context).primaryColor
                                    : AppColors.softText.withValues(alpha: 0.3),
                              ),
                            );
                          }),
                        ),
                        const SizedBox(height: AppSpacing.xl),
                        if (_isLoading)
                          const Padding(
                            padding: EdgeInsets.all(AppSpacing.xxl),
                            child: CircularProgressIndicator(),
                          )
                        else
                          Container(
                            constraints: const BoxConstraints(maxWidth: 320),
                            child: GridView.count(
                              shrinkWrap: true,
                              crossAxisCount: 3,
                              mainAxisSpacing: isSmallHeight ? 8 : 16,
                              crossAxisSpacing: 16,
                              childAspectRatio: isSmallHeight ? 1.6 : 1.2,
                              physics: const NeverScrollableScrollPhysics(),
                              children: [
                                for (var i = 1; i <= 9; i++)
                                  _buildNumpadButton(i.toString()),
                                _buildBiometricButton(),
                                _buildNumpadButton('0'),
                                _buildBackspaceButton(),
                              ],
                            ),
                          ),
                      ],
                      const SizedBox(height: AppSpacing.lg),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
