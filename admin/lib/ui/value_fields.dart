import 'dart:convert';

import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import 'common.dart';

/// The kinds of value the dashboard edits. Numbers are free counters:
/// any value the admin types, not a fixed list.
enum ValueKind { int, number, bool, text, json }

ValueKind valueKindOf(String type) => switch (type) {
  'int' => ValueKind.int,
  'number' => ValueKind.number,
  'bool' => ValueKind.bool,
  'text' => ValueKind.text,
  _ => ValueKind.json,
};

/// Guesses the kind of an existing JSON value (used for `params` objects).
ValueKind inferKind(Object? value) => switch (value) {
  bool() => ValueKind.bool,
  int() => ValueKind.int,
  double() => ValueKind.number,
  String() => ValueKind.text,
  _ => ValueKind.json,
};

/// Text shown in the field for a stored value.
String formatValue(Object? value, ValueKind kind) => switch (kind) {
  ValueKind.text => value as String? ?? '',
  ValueKind.json => const JsonEncoder.withIndent('  ').convert(value),
  _ => value?.toString() ?? '',
};

/// Parses typed text into a value of [kind]. Returns [invalid] when it does not fit.
Object? parseValue(String text, ValueKind kind) {
  final t = text.trim();
  switch (kind) {
    case ValueKind.int:
      final v = int.tryParse(t);
      return (v == null || v < 0) ? invalid : v;
    case ValueKind.number:
      final v = num.tryParse(t);
      return (v == null || v < 0) ? invalid : v;
    case ValueKind.text:
      return text;
    case ValueKind.bool:
      return t == 'true' ? true : (t == 'false' ? false : invalid);
    case ValueKind.json:
      try {
        return jsonDecode(t);
      } on FormatException {
        return invalid;
      }
  }
}

/// Marker for a value that failed to parse.
const Object invalid = _Invalid();

class _Invalid {
  const _Invalid();
}

/// Edits one value of a known kind. Reports every valid change through
/// [onChanged]; invalid text shows an error and reports [invalid].
class ValueEditor extends StatefulWidget {
  const ValueEditor({
    super.key,
    required this.value,
    required this.kind,
    required this.onChanged,
    this.label,
  });

  final Object? value;
  final ValueKind kind;
  final ValueChanged<Object?> onChanged;
  final String? label;

  @override
  State<ValueEditor> createState() => _ValueEditorState();
}

class _ValueEditorState extends State<ValueEditor> {
  late final TextEditingController _c = TextEditingController(
    text: formatValue(widget.value, widget.kind),
  );
  String? _error;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _onText(String text) {
    final v = parseValue(text, widget.kind);
    setState(() => _error = identical(v, invalid) ? _errorText() : null);
    widget.onChanged(v);
  }

  String _errorText() {
    final l10n = context.l10n;
    return switch (widget.kind) {
      ValueKind.int => l10n.invalidInt,
      ValueKind.number => l10n.invalidNumber,
      _ => l10n.invalidJson,
    };
  }

  @override
  Widget build(BuildContext context) {
    if (widget.kind == ValueKind.bool) {
      return Switch(
        value: widget.value == true,
        onChanged: (v) => widget.onChanged(v),
      );
    }
    final numeric =
        widget.kind == ValueKind.int || widget.kind == ValueKind.number;
    final multiline = widget.kind == ValueKind.json;
    final field = TextField(
      controller: _c,
      onChanged: _onText,
      keyboardType: numeric
          ? const TextInputType.numberWithOptions(decimal: true)
          : (multiline ? TextInputType.multiline : TextInputType.text),
      minLines: multiline ? 2 : 1,
      maxLines: multiline ? 8 : 1,
      decoration: InputDecoration(labelText: widget.label, errorText: _error),
    );
    // Numbers and JSON read left-to-right even inside the Arabic UI.
    return numeric || multiline
        ? Directionality(textDirection: TextDirection.ltr, child: field)
        : field;
  }
}

/// Edits a JSON object of parameters (e.g. a format's points). Each key gets
/// an editor for the kind of its current value.
class ParamsEditor extends StatefulWidget {
  const ParamsEditor({
    super.key,
    required this.params,
    required this.onChanged,
  });

  final Map<String, dynamic> params;

  /// Called with the new object, or null while any field is invalid.
  final ValueChanged<Map<String, dynamic>?> onChanged;

  @override
  State<ParamsEditor> createState() => _ParamsEditorState();
}

class _ParamsEditorState extends State<ParamsEditor> {
  late final Map<String, Object?> _values = Map.of(widget.params);
  final Set<String> _invalid = {};

  void _set(String key, Object? v) {
    setState(() {
      if (identical(v, invalid)) {
        _invalid.add(key);
      } else {
        _invalid.remove(key);
        _values[key] = v;
      }
    });
    widget.onChanged(_invalid.isEmpty ? Map.of(_values) : null);
  }

  @override
  Widget build(BuildContext context) {
    if (_values.isEmpty) {
      return Text(
        context.l10n.noParams,
        style: Theme.of(context).textTheme.bodySmall,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final key in widget.params.keys)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Row(
              children: [
                SizedBox(
                  width: 180,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (paramLabel(context, key) case final label?)
                        Text(
                          label,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      KeyLabel(key),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: key == 'board_questions_per_level'
                        ? ChoiceDropdown(
                            value: '${_values[key] ?? 1}',
                            choices: const [Choice('1', '1'), Choice('2', '2')],
                            onChanged: (v) => _set(key, int.parse(v)),
                          )
                        : ValueEditor(
                            value: _values[key],
                            kind: inferKind(widget.params[key]),
                            onChanged: (v) => _set(key, v),
                          ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// The Arabic name of a known parameter key, or null for keys shown as is.
String? paramLabel(BuildContext context, String key) {
  final l10n = context.l10n;
  return switch (key) {
    'board_transfers' => l10n.paramBoardTransfers,
    'board_pass_two_teams_only' => l10n.paramBoardPassTwoTeamsOnly,
    'teams_default' => l10n.paramTeamsDefault,
    'teams_default_count' => l10n.paramTeamsDefaultCount,
    'lobby_start_min_ready' => l10n.paramLobbyStartMinReady,
    'lobby_countdown_ms' => l10n.paramLobbyCountdownMs,
    'lobby_reset_on_join' => l10n.paramLobbyResetOnJoin,
    'lobby_max_resets' => l10n.paramLobbyMaxResets,
    'lobby_early_start' => l10n.paramLobbyEarlyStart,
    'lobby_category_limit' => l10n.paramLobbyCategoryLimit,
    'board_questions_per_level' => l10n.paramBoardQuestionsPerLevel,
    _ => null,
  };
}

/// One allowed value of a setting with a list, and its Arabic label.
class Choice {
  const Choice(this.value, this.label);

  final String value;
  final String label;
}

/// A #RRGGBB colour: a swatch, the code, and a row of quick picks.
class ColorField extends StatefulWidget {
  const ColorField({
    super.key,
    required this.value,
    required this.onChanged,
    this.label,
  });

  final String? value;

  /// Reports the code, '' when cleared, or [invalid] while the typed code
  /// is not #RRGGBB.
  final ValueChanged<Object?> onChanged;
  final String? label;

  static final RegExp pattern = RegExp(r'^#[0-9a-fA-F]{6}$');

  /// Our palette's colours, offered as quick picks.
  static const presets = [
    '#e0287f',
    '#d3237a',
    '#6b3ef0',
    '#7c4dff',
    '#12a6c8',
    '#19b6d9',
    '#ffd23f',
    '#ffc83d',
    '#34c46e',
    '#ff7a1a',
    '#ef3b4f',
    '#cfd6ee',
    '#1b0936',
    '#3d1b75',
    '#ffffff',
  ];

  static Color? parse(String? hex) => hex != null && pattern.hasMatch(hex)
      ? Color(int.parse('ff${hex.substring(1)}', radix: 16))
      : null;

  @override
  State<ColorField> createState() => _ColorFieldState();
}

class _ColorFieldState extends State<ColorField> {
  late final _c = TextEditingController(text: widget.value ?? '');

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _set(String hex) {
    _c.text = hex;
    setState(() {});
    widget.onChanged(hex);
  }

  @override
  Widget build(BuildContext context) {
    final color = ColorField.parse(_c.text.trim());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: color ?? Colors.transparent,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: Theme.of(context).colorScheme.outline,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: TextField(
                  controller: _c,
                  decoration: InputDecoration(
                    labelText: widget.label,
                    hintText: '#RRGGBB',
                    errorText: color == null && _c.text.trim().isNotEmpty
                        ? context.l10n.invalidColor
                        : null,
                  ),
                  onChanged: (v) {
                    setState(() {});
                    widget.onChanged(
                      v.trim().isEmpty
                          ? ''
                          : (ColorField.pattern.hasMatch(v.trim())
                                ? v.trim()
                                : invalid),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            for (final p in ColorField.presets)
              InkWell(
                onTap: () => _set(p),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: ColorField.parse(p),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// One value out of a list.
class ChoiceDropdown extends StatelessWidget {
  const ChoiceDropdown({
    super.key,
    required this.value,
    required this.choices,
    required this.onChanged,
    this.label,
  });

  final String? value;
  final List<Choice> choices;
  final ValueChanged<String> onChanged;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final known = choices.any((c) => c.value == value);
    return DropdownButtonFormField<String>(
      isExpanded: true,
      initialValue: known ? value : null,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final c in choices)
          DropdownMenuItem(value: c.value, child: Text(c.label)),
      ],
      onChanged: (v) {
        if (v != null) onChanged(v);
      },
    );
  }
}

/// Several values out of a list, kept in the list's order.
class ChoiceChips extends StatelessWidget {
  const ChoiceChips({
    super.key,
    required this.values,
    required this.choices,
    required this.onChanged,
  });

  final List<String> values;
  final List<Choice> choices;
  final ValueChanged<List<String>> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: AppSpacing.xs,
    runSpacing: AppSpacing.xs,
    children: [
      for (final c in choices)
        FilterChip(
          label: Text(c.label),
          selected: values.contains(c.value),
          onSelected: (on) {
            final next = {...values};
            on ? next.add(c.value) : next.remove(c.value);
            onChanged([
              for (final x in choices)
                if (next.contains(x.value)) x.value,
            ]);
          },
        ),
    ],
  );
}
