import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/providers/sos_providers.dart';

/// Tactile 3-second hold-to-activate emergency SOS button with deterministic ring progress.
/// Short taps (< [holdDuration]) reset cleanly and never invoke [onActivated].
class SosHoldButton extends StatefulWidget {
  const SosHoldButton({
    super.key,
    required this.onActivated,
    this.holdDuration = const Duration(seconds: 3),
    this.isSubmitting = false,
    this.selectedCategory = SosCategory.darurat,
    this.onCategoryChanged,
    this.showCategoryChips = true,
  });

  final VoidCallback onActivated;
  final Duration holdDuration;
  final bool isSubmitting;
  final SosCategory selectedCategory;
  final ValueChanged<SosCategory>? onCategoryChanged;
  final bool showCategoryChips;

  @override
  State<SosHoldButton> createState() => _SosHoldButtonState();
}

class _SosHoldButtonState extends State<SosHoldButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _isHolding = false;
  bool _shortTapHint = false;
  bool _firedThisHold = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.holdDuration,
    )..addStatusListener(_handleAnimationStatus);
  }

  @override
  void didUpdateWidget(covariant SosHoldButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.holdDuration != widget.holdDuration) {
      _controller.duration = widget.holdDuration;
    }
  }

  @override
  void dispose() {
    _controller.removeStatusListener(_handleAnimationStatus);
    _controller.dispose();
    super.dispose();
  }

  void _handleAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && !_firedThisHold) {
      _firedThisHold = true;
      _isHolding = false;
      HapticFeedback.heavyImpact();
      widget.onActivated();
      _controller.reset();
      if (mounted) {
        setState(() => _shortTapHint = false);
      }
    }
  }

  void _startHold() {
    if (widget.isSubmitting) return;
    _firedThisHold = false;
    setState(() {
      _isHolding = true;
      _shortTapHint = false;
    });
    HapticFeedback.mediumImpact();
    _controller.forward(from: 0);
  }

  void _cancelHold() {
    if (!_isHolding && _controller.value == 0) return;
    final wasIncomplete = !_firedThisHold && _controller.value < 1.0;
    _controller.stop();
    _controller.reset();
    if (mounted) {
      setState(() {
        _isHolding = false;
        _shortTapHint = wasIncomplete;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.showCategoryChips && widget.onCategoryChanged != null) ...[
          Wrap(
            alignment: WrapAlignment.center,
            spacing: CivicTokens.spaceSm,
            runSpacing: CivicTokens.spaceSm,
            children: [
              for (final category in SosCategory.values)
                ChoiceChip(
                  avatar: Icon(category.icon, size: 16),
                  label: Text(category.labelId),
                  selected: widget.selectedCategory == category,
                  onSelected: widget.isSubmitting
                      ? null
                      : (_) => widget.onCategoryChanged!(category),
                ),
            ],
          ),
          const SizedBox(height: CivicTokens.spaceLg),
        ],
        Semantics(
          button: true,
          label: 'Tombol Darurat SOS, tahan 3 detik untuk mengaktifkan',
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (_) => _startHold(),
            onPointerUp: (_) => _cancelHold(),
            onPointerCancel: (_) => _cancelHold(),
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                final remainingSec =
                    ((1.0 - _controller.value) * widget.holdDuration.inMilliseconds / 1000)
                        .ceil()
                        .clamp(1, widget.holdDuration.inSeconds);
                return SizedBox(
                  width: 176,
                  height: 176,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox(
                        width: 176,
                        height: 176,
                        child: CircularProgressIndicator(
                          value: widget.isSubmitting ? null : _controller.value,
                          strokeWidth: 8,
                          backgroundColor: tokens.statusEmergencyTint,
                          color: tokens.statusEmergency,
                        ),
                      ),
                      Container(
                        width: 152,
                        height: 152,
                        decoration: BoxDecoration(
                          color: tokens.statusEmergency,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: tokens.onStatusEmergency.withValues(alpha: 0.25),
                            width: 2,
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(CivicTokens.spaceMd),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.emergency_share_rounded,
                                size: 36,
                                color: tokens.onStatusEmergency,
                              ),
                              const SizedBox(height: CivicTokens.spaceXs),
                              Text(
                                widget.isSubmitting
                                    ? 'MENGIRIM...'
                                    : (_isHolding ? 'TAHAN ${remainingSec}d' : 'SOS DARURAT'),
                                textAlign: TextAlign.center,
                                style: textTheme.titleMedium?.copyWith(
                                  color: tokens.onStatusEmergency,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                widget.isSubmitting
                                    ? 'Menghubungi petugas'
                                    : 'Tahan 3 detik',
                                textAlign: TextAlign.center,
                                style: textTheme.labelSmall?.copyWith(
                                  color: tokens.onStatusEmergency.withValues(alpha: 0.92),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
        const SizedBox(height: CivicTokens.spaceSm),
        Text(
          _shortTapHint
              ? 'Tahan penuh selama 3 detik tanpa dilepas agar alarm SOS terkirim.'
              : 'Ketukan singkat tidak akan memicu alarm. Tahan 3 detik saat kondisi darurat.',
          textAlign: TextAlign.center,
          style: textTheme.bodySmall?.copyWith(
            color: _shortTapHint ? tokens.statusEmergencyText : tokens.inkSecondary,
          ),
        ),
      ],
    );
  }
}
