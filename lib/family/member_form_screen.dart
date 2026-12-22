import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_background.dart';
import '../theme/app_colors.dart';
import '../theme/confirm_dialog.dart';
import '../theme/screen_header.dart';
import 'allergies_field.dart';
import 'past_date_picker.dart';
import 'typed_list.dart';
import 'conditions_field.dart';
import 'family_member.dart';
import 'family_store.dart';
import 'form_parts.dart';

/// Opens the details of [member], or an empty form to add someone new.
Future<void> openMemberForm(
  BuildContext context,
  FamilyStore store, [
  FamilyMember? member,
]) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => MemberFormScreen(store: store, member: member),
  ),
);

class MemberFormScreen extends StatefulWidget {
  const MemberFormScreen({super.key, required this.store, this.member});

  final FamilyStore store;

  /// Null when adding someone new.
  final FamilyMember? member;

  @override
  State<MemberFormScreen> createState() => _MemberFormScreenState();
}

class _MemberFormScreenState extends State<MemberFormScreen> {
  late final _name = TextEditingController(text: widget.member?.name);
  final _otherCondition = TextEditingController();
  final _typedAllergies = TextEditingController();

  late Relationship? _relationship = widget.member?.relationship;
  late DateTime? _dateOfBirth = widget.member?.dateOfBirth;
  late BloodGroup? _bloodGroup = widget.member?.bloodGroup;
  late Gender? _gender = widget.member?.chosenGender;
  late List<String> _conditions = widget.member?.conditions ?? const [];
  late List<String> _allergies = widget.member?.allergies ?? const [];

  /// The answer to "Any allergies?". Null until answered.
  late bool? _hasAllergies = widget.member?.allergies?.isNotEmpty;

  final _nameKey = GlobalKey();
  final _relationshipKey = GlobalKey();
  final _allergiesKey = GlobalKey();

  /// Set after the first try to save, so errors don't show too early.
  bool _checked = false;
  bool _busy = false;
  String? _failure;

  /// What the form held when it opened.
  late final String _original;

  @override
  void initState() {
    super.initState();
    _original = _snapshot();
  }

  @override
  void dispose() {
    _name.dispose();
    _otherCondition.dispose();
    _typedAllergies.dispose();
    super.dispose();
  }

  /// Everything entered, as text, to tell whether something has changed.
  String _snapshot() => [
    _name.text.trim(),
    _relationship?.name,
    _gender?.name,
    _dateOfBirth,
    _bloodGroup?.name,
    ..._conditions,
    _otherCondition.text.trim(),
    _hasAllergies,
    ...?_answeredAllergies,
  ].join('\n');

  String? get _nameError => _name.text.trim().isEmpty ? 'Enter a name' : null;

  /// Another member who is already "Me", if there is one. Only one can be.
  FamilyMember? get _otherMe {
    for (final other in widget.store.members) {
      if (other.relationship == Relationship.self &&
          other.id != widget.member?.id) {
        return other;
      }
    }
    return null;
  }

  String? get _relationshipError => switch (_relationship) {
    null => 'Choose a relationship',
    // Saved as Me before this was checked, it may stay so.
    Relationship.self
        when _otherMe != null &&
            widget.member?.relationship != Relationship.self =>
      '${_otherMe!.name} is already Me. Choose another relationship.',
    _ => null,
  };

  /// Null when the question hasn't been answered. Includes what was typed
  /// without pressing Add.
  List<String>? get _answeredAllergies => switch (_hasAllergies) {
    true => withTyped(_allergies, _typedAllergies.text),
    false => const [],
    null => null,
  };

  String? get _allergiesError =>
      (_hasAllergies ?? false) && _answeredAllergies!.isEmpty
      ? 'Add at least one allergy, or choose No'
      : null;

  Future<void> _pickDate() async {
    FocusScope.of(context).unfocus();
    final picked = await showPastDatePicker(
      context,
      title: 'Date of birth',
      initial: _dateOfBirth ?? DateTime(DateTime.now().year - 30),
    );
    if (picked != null && mounted) setState(() => _dateOfBirth = picked);
  }

  Future<void> _save() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() => _checked = true);
    for (final (error, key) in [
      (_nameError, _nameKey),
      (_relationshipError, _relationshipKey),
      (_allergiesError, _allergiesKey),
    ]) {
      if (error == null) continue;
      await Scrollable.ensureVisible(
        key.currentContext!,
        duration: const Duration(milliseconds: 250),
        alignment: 0.1,
      );
      return;
    }

    final member = FamilyMember(
      id: widget.member?.id,
      addedAt: widget.member?.addedAt,
      name: _name.text.trim(),
      relationship: _relationship!,
      dateOfBirth: _dateOfBirth,
      // Kept only where the relationship doesn't say it.
      chosenGender: _relationship!.gender == null ? _gender : null,
      bloodGroup: _bloodGroup,
      height: widget.member?.height,
      weight: widget.member?.weight,
      // Includes one that was typed without pressing Add.
      conditions: withTypedCondition(_conditions, _otherCondition.text),
      allergies: _answeredAllergies,
    );
    await _run(
      () => widget.store.save(member),
      "Couldn't save. Please try again.",
    );
  }

  Future<void> _delete() async {
    final member = widget.member!;
    final confirmed = await confirm(
      context,
      title: 'Delete Member?',
      message:
          "This permanently deletes the member's details and their history "
          "from this device. It can't be undone.",
      action: 'Delete',
    );
    if (!confirmed || !mounted) return;
    await _run(
      () => widget.store.delete(member),
      "Couldn't delete. Please try again.",
      // Back to the family list, past the details of someone now gone.
      close: (navigator) => navigator.popUntil((route) => route.isFirst),
    );
  }

  /// Does [work], then closes the form, or shows [failure] if it didn't work.
  Future<void> _run(
    Future<void> Function() work,
    String failure, {
    void Function(NavigatorState navigator)? close,
  }) async {
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      await work();
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );
      if (mounted) {
        setState(() {
          _busy = false;
          _failure = failure;
        });
      }
      return;
    }
    if (!mounted) return;
    final navigator = Navigator.of(context);
    close == null ? navigator.pop() : close(navigator);
  }

  Future<void> _leave() async {
    if (_busy) return;
    if (_snapshot() != _original) {
      final discard = await confirm(
        context,
        title: 'Discard changes?',
        message: "What you've entered won't be saved.",
        action: 'Discard',
      );
      if (!discard || !mounted) return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Keeps swipe-to-go-back working until there is something to lose.
      canPop: !_busy && _snapshot() == _original,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: AppBackground(
          showPulse: false,
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ScreenHeader(
                        title: widget.member == null
                            ? 'Add a member'
                            : 'Edit details',
                        onBack: _leave,
                      ),
                      Expanded(child: _buildFields()),
                      _buildSave(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSave() => Padding(
    padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_failure case final failure?)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: ErrorText(failure),
          ),
        FilledButton(
          onPressed: _busy ? null : _save,
          style: FilledButton.styleFrom(minimumSize: const Size(48, 54)),
          child: const Text('Save'),
        ),
      ],
    ),
  );

  Widget _buildFields() {
    final dateOfBirth = _dateOfBirth;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FieldLabel('Name', key: _nameKey),
          TextField(
            key: const ValueKey('name'),
            controller: _name,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            autocorrect: false,
            maxLength: 60,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Ex: Priya Sharma',
              counterText: '',
              errorText: _checked ? _nameError : null,
            ),
          ),
          FieldLabel('Relationship to you', key: _relationshipKey),
          _buildRelationships(),
          if (_checked && _relationshipError != null)
            ErrorText(_relationshipError!),
          // Son, Daughter and the like already say it.
          if (_relationship != null && _relationship!.gender == null) ...[
            const FieldLabel('Gender (optional)'),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final gender in Gender.values)
                  OptionChip(
                    label: gender.label,
                    selected: _gender == gender,
                    // Tapped again, it's unchosen.
                    onSelected: (_) => setState(
                      () => _gender = _gender == gender ? null : gender,
                    ),
                  ),
              ],
            ),
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'Used for the ideal weight in Body & Vitals.',
                style: TextStyle(fontSize: 13, color: AppColors.inkSoft),
              ),
            ),
          ],
          const FieldLabel('Date of birth (optional)'),
          TapField(
            text: dateOfBirth == null
                ? 'Choose a date'
                : MaterialLocalizations.of(context)
                      .formatShortDate(dateOfBirth),
            isEmpty: dateOfBirth == null,
            icon: Icons.calendar_today_rounded,
            onTap: _pickDate,
          ),
          const FieldLabel('Blood group (optional)'),
          _buildBloodGroup(),
          const FieldLabel('Health conditions (optional)'),
          ConditionsField(
            selected: _conditions,
            other: _otherCondition,
            onTyped: () => setState(() {}),
            onChanged: (conditions) => setState(() => _conditions = conditions),
          ),
          FieldLabel('Any allergies? (optional)', key: _allergiesKey),
          AllergiesField(
            answer: _hasAllergies,
            allergies: _allergies,
            typed: _typedAllergies,
            onAnswered: (answer) => setState(() => _hasAllergies = answer),
            onChanged: (allergies) => setState(() => _allergies = allergies),
            onTyped: () => setState(() {}),
          ),
          if (_checked && _allergiesError != null) ErrorText(_allergiesError!),
          if (widget.member != null)
            Padding(
              padding: const EdgeInsets.only(top: 36),
              child: OutlinedButton.icon(
                onPressed: _busy ? null : _delete,
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Delete member'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 54),
                  backgroundColor: AppColors.white,
                  foregroundColor: AppColors.alert,
                  iconColor: AppColors.alert,
                  side: const BorderSide(color: AppColors.alert, width: 1.5),
                  textStyle: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildRelationships() {
    final otherMe = widget.member?.relationship == Relationship.self
        ? null
        : _otherMe;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final relationship in Relationship.values)
              OptionChip(
                label: relationship.label,
                selected: _relationship == relationship,
                onSelected: relationship == Relationship.self && otherMe != null
                    ? null
                    : (_) => setState(() => _relationship = relationship),
              ),
          ],
        ),
        if (otherMe != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              '${otherMe.name} is already Me.',
              style: const TextStyle(fontSize: 13, color: AppColors.inkSoft),
            ),
          ),
      ],
    );
  }

  Widget _buildBloodGroup() => DropdownMenu<BloodGroup?>(
    expandedInsets: EdgeInsets.zero,
    menuHeight: 264,
    requestFocusOnTap: false,
    initialSelection: widget.member?.bloodGroup,
    hintText: 'Not known',
    inputDecorationTheme: Theme.of(context).inputDecorationTheme,
    onSelected: (group) => setState(() => _bloodGroup = group),
    textStyle: const TextStyle(fontSize: 16, color: AppColors.ink),
    trailingIcon: const Icon(
      Icons.keyboard_arrow_down_rounded,
      color: AppColors.green,
    ),
    selectedTrailingIcon: const Icon(
      Icons.keyboard_arrow_up_rounded,
      color: AppColors.green,
    ),
    menuStyle: const MenuStyle(
      backgroundColor: WidgetStatePropertyAll(AppColors.white),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: fieldRadius),
      ),
    ),
    dropdownMenuEntries: [
      const DropdownMenuEntry(value: null, label: 'Not known'),
      for (final group in BloodGroup.values)
        DropdownMenuEntry(value: group, label: group.label),
    ],
  );
}
