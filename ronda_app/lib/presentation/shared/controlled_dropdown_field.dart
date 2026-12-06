import 'package:flutter/material.dart';

/// Controlled Material 3 dropdown field avoiding FormField initialValue desynchronization.
class ControlledDropdownField<T> extends StatelessWidget {
  const ControlledDropdownField({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.decoration = const InputDecoration(),
    this.hint,
    this.disabledHint,
    this.enabled = true,
    this.isDense = true,
  });

  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final InputDecoration decoration;
  final Widget? hint;
  final Widget? disabledHint;
  final bool enabled;
  final bool isDense;

  @override
  Widget build(BuildContext context) {
    final hasMatch = items.any((item) => item.value == value);
    final T? safeValue = hasMatch
        ? value
        : (items.isNotEmpty ? items.first.value : null);
    final effectiveDecoration = decoration.applyDefaults(
      Theme.of(context).inputDecorationTheme,
    );
    final isEmpty =
        items.isEmpty &&
        hint == null &&
        disabledHint == null &&
        effectiveDecoration.hintText == null;

    return InputDecorator(
      decoration: effectiveDecoration,
      isEmpty: isEmpty,
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: safeValue,
          isExpanded: true,
          isDense: isDense,
          hint: hint,
          disabledHint: disabledHint,
          dropdownColor: Theme.of(context).colorScheme.surfaceContainerHigh,
          items: items,
          onChanged: enabled ? onChanged : null,
        ),
      ),
    );
  }
}
