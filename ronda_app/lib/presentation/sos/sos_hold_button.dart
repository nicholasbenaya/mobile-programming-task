import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ronda_app/core/theme/civic_tokens.dart';
import 'package:ronda_app/domain/models/enums.dart';
import 'package:ronda_app/providers/sos_providers.dart';

/// Tactile 3-second hold-to-activate V3 emergency SOS trigger with optional 2-tier selector.
class SosHoldButton extends StatefulWidget {
  const SosHoldButton({
    super.key,
    required this.onActivated,
    this.holdDuration = const Duration(seconds: 3),
    this.isSubmitting = false,
    this.selectedCategory = SosCategory.darurat,
    this.onCategoryChanged,
    this.showCategoryChips = true,
    this.selectedTier = SosTier.regu,
    this.onTierChanged,
    this.showTierSelector = false,
  });

  final VoidCallback onActivated;
  final Duration holdDuration;
  final bool isSubmitting;
  final SosCategory selectedCategory;
  final ValueChanged<SosCategory>? onCategoryChanged;
  final bool showCategoryChips;
  final SosTier selectedTier;
  final ValueChanged<SosTier>? onTierChanged;
  final bool showTierSelector;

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
    _controller = AnimationController(vsync: this, duration: widget.holdDuration)
      ..addStatusListener(_handleAnimationStatus);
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
      if (mounted) setState(() => _shortTapHint = false);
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

  Widget _tierCard(BuildContext context, SosTier tier) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final selected = widget.selectedTier == tier;
    final isMassal = tier == SosTier.massal;
    final accent = isMassal ? tokens.statusEmergencyText : tokens.brandPrimary;
    return Material(
      color: (selected && isMassal) ? tokens.statusEmergencyTint : tokens.surfaceSubtle,
      borderRadius: BorderRadius.circular(CivicTokens.radiusControl),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.isSubmitting ? null : () => widget.onTierChanged!(tier),
        child: Padding(
          padding: const EdgeInsets.all(CivicTokens.spaceMd),
          child: Row(
            children: [
              Icon(
                selected ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded,
                size: 20,
                color: selected ? accent : tokens.inkSecondary,
              ),
              const SizedBox(width: CivicTokens.spaceMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tier.labelId,
                      style: textTheme.titleSmall?.copyWith(
                        color: selected ? accent : tokens.inkPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(tier.subtitleId, style: textTheme.bodySmall?.copyWith(color: tokens.inkSecondary)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    final renderTiers = (widget.showTierSelector || widget.onTierChanged != null) && widget.onTierChanged != null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (renderTiers) ...[
          for (final tier in SosTier.values) ...[
            _tierCard(context, tier),
            const SizedBox(height: CivicTokens.spaceSm),
          ],
          const SizedBox(height: CivicTokens.spaceSm),
        ],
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
                  onSelected: widget.isSubmitting ? null : (_) => widget.onCategoryChanged!(category),
                ),
            ],
          ),
          const SizedBox(height: CivicTokens.spaceLg),
        ],
        Center(
          child: Semantics(
            button: true,
            label: 'Tombol Panggilan Darurat SOS, tahan 3 detik untuk mengaktifkan',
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
                          padding: const EdgeInsets.all(CivicTokens.spaceMd),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.emergency_share_rounded, size: 36, color: tokens.onStatusEmergency),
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
                                widget.isSubmitting ? 'Menghubungi regu' : 'Tahan 3 detik',
                                textAlign: TextAlign.center,
                                style: textTheme.labelSmall?.copyWith(
                                  color: tokens.onStatusEmergency.withValues(alpha: 0.92),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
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

/// Borderless V3 fallback guidance card when outside 1 km of active sites.
class Emergency110GuidanceCard extends StatelessWidget {
  const Emergency110GuidanceCard({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.civicTokens;
    final textTheme = Theme.of(context).textTheme;
    Widget pill(String label) => Material(
      color: tokens.statusEmergency,
      borderRadius: BorderRadius.circular(CivicTokens.radiusChip),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: CivicTokens.spaceMd, vertical: CivicTokens.spaceSm),
        child: Text(
          label,
          style: textTheme.labelLarge?.copyWith(color: tokens.onStatusEmergency, fontWeight: FontWeight.w800),
        ),
      ),
    );

    return Material(
      color: tokens.statusEmergencyTint,
      borderRadius: BorderRadius.circular(CivicTokens.radiusCard),
      child: Padding(
        padding: const EdgeInsets.all(CivicTokens.spaceLg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.phone_in_talk_rounded, color: tokens.statusEmergencyText, size: 22),
                const SizedBox(width: CivicTokens.spaceSm),
                Expanded(
                  child: Text(
                    'Di Luar Jangkauan Wilayah Aktif (> 1 km)',
                    style: textTheme.titleMedium?.copyWith(color: tokens.statusEmergencyText),
                  ),
                ),
              ],
            ),
            const SizedBox(height: CivicTokens.spaceXs),
            Text(
              'Belum ada regu patroli aktif dalam radius 1 km dari lokasi Anda. Untuk keadaan darurat segera hubungi layanan resmi:',
              style: textTheme.bodySmall?.copyWith(color: tokens.inkPrimary),
            ),
            const SizedBox(height: CivicTokens.spaceMd),
            Wrap(
              spacing: CivicTokens.spaceSm,
              runSpacing: CivicTokens.spaceSm,
              children: [pill('110 · Kepolisian'), pill('112 · Darurat Nasional')],
            ),
          ],
        ),
      ),
    );
  }
}
