import 'package:flutter/material.dart';
import '../theme/obsidian_tokens.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../l10n/app_localizations.dart';
import '../models/config_models.dart';
import '../models/gamepad_models.dart';
import '../services/gamepad_service.dart';
import '../services/image_utils.dart';
import '../theme/obsidian_ui_theme.dart';
import '../theme/obsidian_responsive.dart';
import 'inline_camera_capture_dialog.dart';
import 'obsidian_image_preview_card.dart' show photoWidget;
import 'timer_field_widget.dart';

class DynamicFieldWidget extends StatelessWidget {
  final ScoutingFieldModel field;
  final dynamic currentValue;
  final ValueChanged<dynamic> onChanged;
  final String? currentPhase;

  const DynamicFieldWidget({
    super.key,
    required this.field,
    required this.currentValue,
    required this.onChanged,
    this.currentPhase,
  });

  @override
  Widget build(BuildContext context) {
    final type = field.type.toLowerCase();
    final tertiaryTextColor = ObsidianUITheme.getTertiaryTextColor(context);
    final isDesktop = ObsidianResponsive.isDesktop(context);

    // 1. SECTION HEADER / DIVIDER
    if (type == 'section' || type == 'header' || type == 'divider') {
      final primaryTextColor = ObsidianUITheme.getPrimaryTextColor(context);
      final borderColor = ObsidianUITheme.getBorderColor(context);
      return Padding(
        padding: EdgeInsets.only(top: isDesktop ? 16.0 : 20.0, bottom: isDesktop ? 6.0 : 10.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 4,
                  height: 18,
                  decoration: BoxDecoration(
                    color: ObsidianUITheme.primaryAccent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    field.label.isNotEmpty ? field.label : 'Section',
                    style: TextStyle(
                      fontSize: isDesktop ? 15.0 : 16.5,
                      fontWeight: FontWeight.bold,
                      color: primaryTextColor,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Divider(color: borderColor.withValues(alpha: 0.5), height: 1),
          ],
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.symmetric(vertical: isDesktop ? 4.0 : 8.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildFieldControl(context, type, isDesktop),
          if (field.description != null && field.description!.isNotEmpty && type != 'section')
            Padding(
              padding: const EdgeInsets.only(top: 3.0, left: 2.0),
              child: Text(
                field.description!,
                style: TextStyle(fontSize: isDesktop ? 10.5 : 11.5, color: tertiaryTextColor),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFieldControl(BuildContext context, String type, bool isDesktop) {
    final primaryTextColor = ObsidianUITheme.getPrimaryTextColor(context);
    final secondaryTextColor = ObsidianUITheme.getSecondaryTextColor(context);
    final tertiaryTextColor = ObsidianUITheme.getTertiaryTextColor(context);
    final faintTextColor = ObsidianUITheme.getFaintTextColor(context);
    final borderColor = ObsidianUITheme.getBorderColor(context);
    final surfaceColor = ObsidianUITheme.getSurfaceColor(context);

    final labelFontSize = isDesktop ? 13.0 : 14.5;

    // Lookup controller bindings for tooltips / badges
    final activeProfile = GamepadService.instance.activeProfile;
    final showTooltips = activeProfile != null && activeProfile.enabled && activeProfile.showTooltips;
    GamepadBinding? incBinding;
    GamepadBinding? decBinding;
    GamepadBinding? toggleBinding;
    GamepadBinding? cycleBinding;

    if (showTooltips) {
      for (final b in activeProfile.bindings) {
        final bindingPhase = b.phase;
        final phaseMatch = bindingPhase == 'global' ||
            currentPhase == null ||
            bindingPhase.toLowerCase() == currentPhase?.toLowerCase();
        if (b.targetFieldId == field.id && phaseMatch) {
          if (b.actionType == GamepadActionType.increment) incBinding = b;
          if (b.actionType == GamepadActionType.decrement) decBinding = b;
          if (b.actionType == GamepadActionType.toggle) toggleBinding = b;
          if (b.actionType == GamepadActionType.cycleOption) cycleBinding = b;
        }
      }
    }

    switch (type) {
      // 2. COUNTER / NUMBER
      case 'counter':
      case 'number':
      case 'stepper':
        int minVal = field.min ?? 0;
        int maxVal = (field.max != null && field.max! > minVal) ? field.max! : 999999;
        int stepVal = (field.step != null && field.step! > 0) ? field.step! : 1;
        int? doubleStep = (field.doubleStep != null && field.doubleStep! > 0) ? field.doubleStep : null;
        bool hasDoubleStep = doubleStep != null && doubleStep > 0;
        num val = (currentValue is num)
            ? (type == 'number' ? currentValue : currentValue.toInt())
            : minVal;

        final decTooltip = decBinding != null
            ? 'Gamepad: Press ${GamepadService.getButtonDisplayName(decBinding.inputKey, controllerType: activeProfile?.controllerType ?? 'xbox')} to subtract'
            : 'Subtract $stepVal';
        final incTooltip = incBinding != null
            ? 'Gamepad: Press ${GamepadService.getButtonDisplayName(incBinding.inputKey, controllerType: activeProfile?.controllerType ?? 'xbox')} to add'
            : 'Add $stepVal';

        final badgesWidget = (decBinding != null || incBinding != null)
            ? Wrap(
                spacing: 4.0,
                runSpacing: 2.0,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (decBinding != null)
                    _buildGamepadBadge(decBinding.inputKey, color: Colors.redAccent.shade200, labelPrefix: '- '),
                  if (incBinding != null)
                    _buildGamepadBadge(incBinding.inputKey, color: ObsidianUITheme.primaryAccent, labelPrefix: '+ '),
                ],
              )
            : null;

        final labelWidget = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              context.tr(field.label),
              style: TextStyle(fontSize: labelFontSize, color: primaryTextColor, fontWeight: FontWeight.w500),
            ),
            if (badgesWidget != null) ...[
              const SizedBox(height: 3.0),
              badgesWidget,
            ],
          ],
        );

        if (hasDoubleStep) {
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(child: labelWidget),
              const SizedBox(width: 8.0),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildStepButton(
                    context: context,
                    label: '-$doubleStep',
                    onPressed: val > minVal ? () => onChanged((val - doubleStep).clamp(minVal, maxVal)) : null,
                    isAccent: false,
                    isDesktop: isDesktop,
                  ),
                  const SizedBox(width: 4.0),
                  Tooltip(
                    message: decTooltip,
                    child: _buildStepButton(
                      context: context,
                      label: '-$stepVal',
                      onPressed: val > minVal ? () => onChanged((val - stepVal).clamp(minVal, maxVal)) : null,
                      isAccent: false,
                      isDesktop: isDesktop,
                    ),
                  ),
                  const SizedBox(width: 6.0),
                  Container(
                    constraints: BoxConstraints(minWidth: isDesktop ? 34.0 : 40.0),
                    alignment: Alignment.center,
                    padding: EdgeInsets.symmetric(horizontal: isDesktop ? 8.0 : 10.0, vertical: isDesktop ? 4.0 : 8.0),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(isDesktop ? 8.0 : 10.0),
                      color: ObsidianUITheme.primaryAccent.withValues(alpha: 0.25),
                      border: Border.all(color: ObsidianUITheme.getGlassBorderColor(context)),
                    ),
                    child: Text(
                      '$val',
                      style: ObsidianUITheme.tabularFigures(style: TextStyle(fontWeight: FontWeight.bold, fontSize: isDesktop ? 14.0 : 16.0, color: primaryTextColor)),
                    ),
                  ),
                  const SizedBox(width: 6.0),
                  Tooltip(
                    message: incTooltip,
                    child: _buildStepButton(
                      context: context,
                      label: '+$stepVal',
                      onPressed: val < maxVal ? () => onChanged((val + stepVal).clamp(minVal, maxVal)) : null,
                      isAccent: true,
                      isDesktop: isDesktop,
                    ),
                  ),
                  const SizedBox(width: 4.0),
                  _buildStepButton(
                    context: context,
                    label: '+$doubleStep',
                    onPressed: val < maxVal ? () => onChanged((val + doubleStep).clamp(minVal, maxVal)) : null,
                    isAccent: true,
                    isDesktop: isDesktop,
                  ),
                ],
              ),
            ],
          );
        }

        if (isDesktop) {
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(child: labelWidget),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Tooltip(
                    message: decTooltip,
                    child: IconButton(
                      onPressed: val > minVal
                          ? () {
                              HapticFeedback.lightImpact();
                              onChanged((val - stepVal).clamp(minVal, maxVal));
                            }
                          : null,
                      icon: Icon(Icons.remove_circle_outline, color: secondaryTextColor, size: 20.0),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 32.0, minHeight: 32.0),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 4.0),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8.0),
                      color: ObsidianUITheme.primaryAccent.withValues(alpha: 0.25),
                      border: Border.all(color: ObsidianUITheme.getGlassBorderColor(context)),
                    ),
                    child: Text(
                      '$val',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14.0, color: primaryTextColor),
                    ),
                  ),
                  Tooltip(
                    message: incTooltip,
                    child: IconButton(
                      onPressed: val < maxVal
                          ? () {
                              HapticFeedback.lightImpact();
                              onChanged((val + stepVal).clamp(minVal, maxVal));
                            }
                          : null,
                      icon: Icon(Icons.add_circle_outline, color: ObsidianUITheme.primaryAccent, size: 20.0),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 32.0, minHeight: 32.0),
                    ),
                  ),
                ],
              ),
            ],
          );
        }

        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(child: labelWidget),
            Container(
              decoration: BoxDecoration(
                color: surfaceColor,
                borderRadius: BorderRadius.circular(ObsidianTokens.radiusPill),
                border: Border.all(color: borderColor, width: 1.0),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Tooltip(
                    message: decTooltip,
                    child: InkWell(
                      onTap: val > minVal
                          ? () {
                              HapticFeedback.lightImpact();
                              onChanged((val - stepVal).clamp(minVal, maxVal));
                            }
                          : null,
                      borderRadius: const BorderRadius.horizontal(left: Radius.circular(7.0)),
                      child: Container(
                        constraints: const BoxConstraints(minWidth: 56.0, minHeight: 56.0),
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.remove_circle_outline,
                          color: val > minVal ? primaryTextColor : faintTextColor,
                          size: 20.0,
                        ),
                      ),
                    ),
                  ),
                  Container(
                    height: 24.0,
                    width: 1.0,
                    color: borderColor,
                  ),
                  Container(
                    constraints: const BoxConstraints(minWidth: 48.0),
                    padding: const EdgeInsets.symmetric(horizontal: 10.0),
                    alignment: Alignment.center,
                    child: Text(
                      '$val',
                      style: ObsidianUITheme.tabularFigures(
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16.0,
                          color: primaryTextColor,
                        ),
                      ),
                    ),
                  ),
                  Container(
                    height: 24.0,
                    width: 1.0,
                    color: borderColor,
                  ),
                  Tooltip(
                    message: incTooltip,
                    child: InkWell(
                      onTap: val < maxVal
                          ? () {
                              HapticFeedback.lightImpact();
                              onChanged((val + stepVal).clamp(minVal, maxVal));
                            }
                          : null,
                      borderRadius: const BorderRadius.horizontal(right: Radius.circular(7.0)),
                      child: Container(
                        constraints: const BoxConstraints(minWidth: 56.0, minHeight: 56.0),
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.add_circle_outline,
                          color: val < maxVal ? ObsidianUITheme.getPrimaryAccent(context) : faintTextColor,
                          size: 20.0,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );

      // 3. SLIDER / RANGE
      case 'slider':
      case 'range':
        double minVal = (field.min ?? 0).toDouble();
        double rawMax = (field.max ?? 10).toDouble();
        double maxVal = rawMax > minVal ? rawMax : minVal + 1.0;
        double stepVal = (field.step != null && field.step! > 0) ? field.step!.toDouble() : 1.0;
        double current = (currentValue is num) ? (currentValue as num).toDouble() : minVal;
        if (current < minVal) current = minVal;
        if (current > maxVal) current = maxVal;

        final rawDivisions = ((maxVal - minVal) / stepVal).round();
        final int? divisions = rawDivisions >= 1 ? rawDivisions : null;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  field.label,
                  style: TextStyle(fontSize: labelFontSize, color: primaryTextColor, fontWeight: FontWeight.w500),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 2.0),
                  decoration: BoxDecoration(
                    color: ObsidianUITheme.primaryAccent.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(6.0),
                    border: Border.all(color: ObsidianUITheme.primaryAccent.withValues(alpha: 0.4)),
                  ),
                  child: Text(
                    stepVal < 1 ? current.toStringAsFixed(1) : current.toInt().toString(),
                    style: TextStyle(fontSize: isDesktop ? 11.5 : 13.0, fontWeight: FontWeight.bold, color: ObsidianUITheme.primaryAccent),
                  ),
                ),
              ],
            ),
            SliderTheme(
              data: SliderThemeData(
                activeTrackColor: ObsidianUITheme.primaryAccent,
                inactiveTrackColor: borderColor,
                thumbColor: ObsidianUITheme.primaryAccent,
                overlayColor: ObsidianUITheme.primaryAccent.withValues(alpha: 0.2),
                valueIndicatorColor: surfaceColor,
                valueIndicatorTextStyle: TextStyle(color: primaryTextColor),
              ),
              child: Slider(
                value: current,
                min: minVal,
                max: maxVal,
                divisions: divisions,
                label: stepVal < 1 ? current.toStringAsFixed(1) : current.toInt().toString(),
                onChanged: (val) {
                  onChanged(stepVal < 1 ? val : val.round());
                },
              ),
            ),
          ],
        );

      // TIMER / STOPWATCH
      case 'timer':
      case 'stopwatch':
        return TimerFieldWidget(
          key: ValueKey('timer-${field.id}'),
          field: field,
          value: currentValue,
          onChanged: onChanged,
          isDesktop: isDesktop,
        );

      // 4. RATING / STARS
      case 'rating':
      case 'stars':
        int maxRating = (field.max ?? 5).clamp(1, 20);
        int currentRating = (currentValue is num) ? (currentValue as num).toInt() : (field.min ?? 1);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              field.label,
              style: TextStyle(fontSize: labelFontSize, color: primaryTextColor, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 4.0),
            Wrap(
              spacing: 2.0,
              children: List.generate(maxRating, (idx) {
                final starNum = idx + 1;
                final isSelected = starNum <= currentRating;
                return IconButton(
                  padding: EdgeInsets.all(isDesktop ? 4.0 : 10.0),
                  constraints: BoxConstraints(
                    minWidth: isDesktop ? 32.0 : 48.0,
                    minHeight: isDesktop ? 32.0 : 48.0,
                  ),
                  icon: Icon(
                    isSelected ? Icons.star_rounded : Icons.star_border_rounded,
                    color: isSelected ? ObsidianUITheme.warningOrange : faintTextColor,
                    size: isDesktop ? 22.0 : 32.0,
                  ),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    onChanged(starNum);
                  },
                );
              }),
            ),
          ],
        );

      // 5. TOGGLE / BOOLEAN / CHECKBOX
      case 'toggle':
      case 'boolean':
      case 'checkbox':
        bool val = currentValue == true || currentValue == 1 || currentValue == 'true';
        return SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: isDesktop,
          title: Row(
            children: [
              Expanded(
                child: Text(
                  field.label,
                  style: TextStyle(color: primaryTextColor, fontSize: labelFontSize),
                ),
              ),
              if (toggleBinding != null) ...[
                const SizedBox(width: 4.0),
                _buildGamepadBadge(toggleBinding.inputKey, color: ObsidianUITheme.primaryAccent),
              ],
            ],
          ),
          value: val,
          activeThumbColor: ObsidianUITheme.primaryAccent,
          activeTrackColor: ObsidianUITheme.primaryAccent.withValues(alpha: 0.4),
          onChanged: (bool newValue) {
            HapticFeedback.selectionClick();
            onChanged(newValue);
          },
        );

      // 6. RADIO / SEGMENTED
      case 'radio':
      case 'choice':
        String selectedVal = currentValue?.toString() ?? (field.options.isNotEmpty ? field.options.first.value : '');
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6.0,
              runSpacing: 2.0,
              children: [
                Text(
                  field.label,
                  style: TextStyle(fontSize: labelFontSize, color: primaryTextColor, fontWeight: FontWeight.w500),
                ),
                if (cycleBinding != null)
                  _buildGamepadBadge(cycleBinding.inputKey, color: ObsidianUITheme.secondaryAccent, labelPrefix: 'Cycle: '),
              ],
            ),
            const SizedBox(height: 6.0),
            Wrap(
              spacing: isDesktop ? 6.0 : 8.0,
              runSpacing: isDesktop ? 6.0 : 8.0,
              children: field.options.map((opt) {
                final isSelected = selectedVal == opt.value;
                return ChoiceChip(
                  label: Padding(
                    padding: EdgeInsets.symmetric(horizontal: isDesktop ? 4.0 : 6.0, vertical: isDesktop ? 2.0 : 4.0),
                    child: Text(opt.label, style: TextStyle(fontSize: isDesktop ? 12.0 : 14.0)),
                  ),
                  selected: isSelected,
                  selectedColor: ObsidianUITheme.primaryAccent,
                  backgroundColor: ObsidianUITheme.isDark(context) ? Colors.white10 : Colors.black.withValues(alpha: 0.05),
                  materialTapTargetSize: isDesktop ? MaterialTapTargetSize.shrinkWrap : MaterialTapTargetSize.padded,
                  labelPadding: EdgeInsets.zero,
                  padding: EdgeInsets.symmetric(horizontal: isDesktop ? 6.0 : 10.0, vertical: isDesktop ? 4.0 : 8.0),
                  labelStyle: TextStyle(
                    color: isSelected ? Colors.white : secondaryTextColor,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  ),
                  onSelected: (selected) {
                    if (selected) {
                      HapticFeedback.selectionClick();
                      onChanged(opt.value);
                    }
                  },
                );
              }).toList(),
            ),
          ],
        );

      // 7. MULTISELECT / CHECKBOX-GROUP
      case 'multiselect':
      case 'multi-select':
        List<String> selectedList = [];
        if (currentValue is List) {
          selectedList = (currentValue as List).map((e) => e.toString()).toList();
        } else if (currentValue is String && (currentValue as String).isNotEmpty) {
          selectedList = (currentValue as String).split(',');
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              field.label,
              style: TextStyle(fontSize: 14.5, color: primaryTextColor, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 8.0),
            Wrap(
              spacing: 8.0,
              runSpacing: 8.0,
              children: field.options.map((opt) {
                final isSelected = selectedList.contains(opt.value);
                return FilterChip(
                  label: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6.0, vertical: 4.0),
                    child: Text(opt.label, style: const TextStyle(fontSize: 14.0)),
                  ),
                  selected: isSelected,
                  selectedColor: ObsidianUITheme.primaryAccent,
                  backgroundColor: ObsidianUITheme.isDark(context) ? Colors.white10 : Colors.black.withValues(alpha: 0.05),
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  labelPadding: EdgeInsets.zero,
                  padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 8.0),
                  labelStyle: TextStyle(
                    color: isSelected ? Colors.white : secondaryTextColor,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  ),
                  onSelected: (selected) {
                    HapticFeedback.selectionClick();
                    final newList = List<String>.from(selectedList);
                    if (selected) {
                      newList.add(opt.value);
                    } else {
                      newList.remove(opt.value);
                    }
                    onChanged(newList);
                  },
                );
              }).toList(),
            ),
          ],
        );

      // 8. SELECT / DROPDOWN
      case 'select':
      case 'dropdown':
        final seenOptionValues = <String>{};
        final uniqueOptions = <ScoutingOptionModel>[];
        for (final opt in field.options) {
          if (seenOptionValues.add(opt.value)) {
            uniqueOptions.add(opt);
          }
        }
        String val = currentValue?.toString() ?? (uniqueOptions.isNotEmpty ? uniqueOptions.first.value : '');
        final cycleTooltip = cycleBinding != null
            ? 'Gamepad: Press ${GamepadService.getButtonDisplayName(cycleBinding.inputKey, controllerType: activeProfile?.controllerType ?? 'xbox')} to cycle options'
            : null;

        final currentSelectedVal = uniqueOptions.any((o) => o.value == val) ? val : (uniqueOptions.isNotEmpty ? uniqueOptions.first.value : null);
        final dropdownWidget = DropdownButtonFormField<String>(
          key: ValueKey('select_${field.id}_$currentSelectedVal'),
          isExpanded: true,
          initialValue: currentSelectedVal,
          dropdownColor: surfaceColor,
          style: TextStyle(color: primaryTextColor),
          decoration: InputDecoration(
            labelText: field.label,
            hintText: field.placeholder,
            labelStyle: TextStyle(color: secondaryTextColor),
            suffixIcon: cycleBinding != null
                ? Padding(
                    padding: const EdgeInsets.only(right: 8.0),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        _buildGamepadBadge(cycleBinding.inputKey, color: ObsidianUITheme.secondaryAccent, labelPrefix: 'Cycle: '),
                      ],
                    ),
                  )
                : null,
            enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: borderColor)),
            focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: ObsidianUITheme.primaryAccent)),
          ),
          items: uniqueOptions.map((opt) {
            return DropdownMenuItem<String>(
              value: opt.value,
              child: Text(opt.label, overflow: TextOverflow.ellipsis),
            );
          }).toList(),
          onChanged: (String? newSelection) {
            if (newSelection != null) {
              HapticFeedback.selectionClick();
              onChanged(newSelection);
            }
          },
        );

        if (cycleTooltip != null) {
          return Tooltip(message: cycleTooltip, child: dropdownWidget);
        }
        return dropdownWidget;

      // 9. TEXTAREA
      case 'textarea':
      case 'notes':
        String val = currentValue?.toString() ?? '';
        return _ObsidianDynamicTextField(
          key: ValueKey('textarea_${field.id}'),
          fieldId: field.id,
          value: val,
          maxLines: 3,
          style: TextStyle(color: primaryTextColor),
          decoration: InputDecoration(
            labelText: context.tr(field.label),
            hintText: field.placeholder != null ? context.tr(field.placeholder!) : 'Enter comments...',
            hintStyle: TextStyle(color: tertiaryTextColor, fontSize: 13.0),
            labelStyle: TextStyle(color: secondaryTextColor),
            enabledBorder: OutlineInputBorder(
              borderSide: BorderSide(color: borderColor),
              borderRadius: const BorderRadius.all(Radius.circular(ObsidianTokens.radius)),
            ),
            focusedBorder: OutlineInputBorder(
              borderSide: BorderSide(color: ObsidianUITheme.primaryAccent),
              borderRadius: const BorderRadius.all(Radius.circular(ObsidianTokens.radius)),
            ),
          ),
          onChanged: (text) => onChanged(text),
        );

      // 10. TEXT (STATIC TEXT DISPLAY)
      case 'text':
      case 'static_text':
      case 'label':
      case 'info':
        final labelText = context.tr(field.label);
        final placeholderText = field.placeholder != null ? context.tr(field.placeholder!) : null;
        return Container(
          key: ValueKey('text_static_${field.id}'),
          width: double.infinity,
          margin: const EdgeInsets.symmetric(vertical: 2.0),
          padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 10.0),
          decoration: BoxDecoration(
            color: surfaceColor.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(ObsidianTokens.radiusPill),
            border: Border.all(color: borderColor.withValues(alpha: 0.6)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                labelText,
                style: TextStyle(
                  color: primaryTextColor,
                  fontSize: 14.0,
                  fontWeight: FontWeight.w500,
                  height: 1.3,
                ),
              ),
              if (placeholderText != null && placeholderText.isNotEmpty) ...[
                const SizedBox(height: 4.0),
                Text(
                  placeholderText,
                  style: TextStyle(
                    color: tertiaryTextColor,
                    fontSize: 12.0,
                    height: 1.2,
                  ),
                ),
              ],
            ],
          ),
        );

      // 11. IMAGE / PHOTO UPLOAD
      case 'image':
      case 'image_upload':
      case 'photo':
        return _buildImageUploadField(context);

      default:
        String val = currentValue?.toString() ?? '';
        return _ObsidianDynamicTextField(
          key: ValueKey('field_${field.id}'),
          fieldId: field.id,
          value: val,
          maxLines: 1,
          style: TextStyle(color: primaryTextColor),
          decoration: InputDecoration(
            labelText: context.tr(field.label),
            hintText: field.placeholder != null ? context.tr(field.placeholder!) : null,
            hintStyle: TextStyle(color: tertiaryTextColor, fontSize: 13.0),
            labelStyle: TextStyle(color: secondaryTextColor),
            enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: borderColor)),
            focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: ObsidianUITheme.primaryAccent)),
          ),
          onChanged: (text) => onChanged(text),
        );
    }
  }

  Widget _buildStepButton({
    required BuildContext context,
    required String label,
    required VoidCallback? onPressed,
    required bool isAccent,
    bool isDesktop = false,
  }) {
    final borderColor = ObsidianUITheme.getBorderColor(context);
    final primaryTextColor = ObsidianUITheme.getPrimaryTextColor(context);
    final faintTextColor = ObsidianUITheme.getFaintTextColor(context);
    final isEnabled = onPressed != null;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: isEnabled
            ? () {
                HapticFeedback.lightImpact();
                onPressed();
              }
            : null,
        borderRadius: BorderRadius.circular(isDesktop ? 6.0 : 8.0),
        child: Container(
          constraints: BoxConstraints(
            minWidth: isDesktop ? 32.0 : 40.0,
            minHeight: isDesktop ? 28.0 : 38.0,
          ),
          padding: EdgeInsets.symmetric(
            horizontal: isDesktop ? 6.0 : 8.0,
            vertical: isDesktop ? 3.0 : 6.0,
          ),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(isDesktop ? 6.0 : 8.0),
            color: isEnabled
                ? (isAccent
                    ? ObsidianUITheme.primaryAccent.withValues(alpha: 0.18)
                    : ObsidianUITheme.getGlassSurfaceColor(context))
                : ObsidianUITheme.getGlassSurfaceColor(context).withValues(alpha: 0.05),
            border: Border.all(
              color: isEnabled
                  ? (isAccent ? ObsidianUITheme.primaryAccent.withValues(alpha: 0.6) : borderColor)
                  : borderColor.withValues(alpha: 0.2),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: isDesktop ? 11.5 : 13.0,
              fontWeight: FontWeight.bold,
              color: isEnabled
                  ? (isAccent ? ObsidianUITheme.primaryAccent : primaryTextColor)
                  : faintTextColor,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildImageUploadField(BuildContext context) {
    final primaryTextColor = ObsidianUITheme.getPrimaryTextColor(context);
    final secondaryTextColor = ObsidianUITheme.getSecondaryTextColor(context);
    final tertiaryTextColor = ObsidianUITheme.getTertiaryTextColor(context);
    final surfaceColor = ObsidianUITheme.getGlassSurfaceColor(context);
    final borderColor = ObsidianUITheme.getGlassBorderColor(context);

    final String? imgStr = currentValue is String && (currentValue as String).isNotEmpty ? currentValue as String : null;
    // A new capture is a data URL; a saved photo may be a blob-store path on the server.
    final Widget? imgWidget = photoWidget(imgStr, fit: BoxFit.contain);

    Future<void> pickPhoto(ImageSource source) async {
      if (source == ImageSource.camera) {
        final result = await InlineCameraCaptureDialog.show(context);
        if (result != null) {
          onChanged(result.dataUrl);
        }
      } else {
        final result = await ImageProcessingUtils.pickAndProcessImage(source: source);
        if (result != null) {
          onChanged(result.dataUrl);
        }
      }
    }

    void showSourceSelector() {
      showModalBottomSheet(
        context: context,
        backgroundColor: surfaceColor,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(ObsidianTokens.radius)),
        ),
        builder: (ctx) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16.0, horizontal: 20.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Text(
                  context.tr(field.label),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: primaryTextColor,
                  ),
                ),
                const SizedBox(height: 16),
                ListTile(
                  leading: Icon(Icons.camera_alt_outlined, color: ObsidianUITheme.primaryAccent),
                  title: Text('Take Photo with Camera', style: TextStyle(color: primaryTextColor, fontWeight: FontWeight.w600)),
                  subtitle: Text('Take a live mechanism snapshot', style: TextStyle(color: secondaryTextColor, fontSize: 12)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  tileColor: Colors.white.withValues(alpha: 0.05),
                  onTap: () {
                    Navigator.pop(ctx);
                    pickPhoto(ImageSource.camera);
                  },
                ),
                const SizedBox(height: 10),
                ListTile(
                  leading: Icon(Icons.photo_library_outlined, color: ObsidianUITheme.secondaryAccent),
                  title: Text('Choose from Gallery', style: TextStyle(color: primaryTextColor, fontWeight: FontWeight.w600)),
                  subtitle: Text('Pick an existing photo from device', style: TextStyle(color: secondaryTextColor, fontSize: 12)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  tileColor: Colors.white.withValues(alpha: 0.05),
                  onTap: () {
                    Navigator.pop(ctx);
                    pickPhoto(ImageSource.gallery);
                  },
                ),
              ],
            ),
          ),
        ),
      );
    }

    void showImageZoomDialog() {
      if (imgWidget == null) return;
      showDialog(
        context: context,
        builder: (ctx) => Dialog(
          backgroundColor: Colors.black.withValues(alpha: 0.92),
          insetPadding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(12.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        context.tr(field.label),
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white70),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: InteractiveViewer(
                  panEnabled: true,
                  minScale: 0.5,
                  maxScale: 4.0,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(ObsidianTokens.radiusPill),
                    child: imgWidget,
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      );
    }

    return Container(
      key: ValueKey('image_field_${field.id}'),
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 4.0),
      padding: const EdgeInsets.all(12.0),
      decoration: BoxDecoration(
        color: surfaceColor.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(ObsidianTokens.radius),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                context.tr(field.label),
                style: TextStyle(
                  fontSize: 14.5,
                  color: primaryTextColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (field.required && imgWidget == null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: ObsidianUITheme.errorRed.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text(
                    'Required',
                    style: TextStyle(color: ObsidianUITheme.errorRed, fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8.0),
          if (imgWidget != null) ...[
            GestureDetector(
              onTap: showImageZoomDialog,
              child: Stack(
                alignment: Alignment.bottomRight,
                children: [
                  Container(
                    height: 180,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.black38,
                      borderRadius: BorderRadius.circular(ObsidianTokens.radiusPill),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(ObsidianTokens.radiusPill),
                      child: imgWidget,
                    ),
                  ),
                  Container(
                    margin: const EdgeInsets.all(8),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.zoom_in, size: 14, color: ObsidianUITheme.primaryAccent),
                        const SizedBox(width: 4),
                        const Text(
                          'Tap to Zoom',
                          style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w500),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8.0),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: ObsidianUITheme.primaryAccent.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'Cleaned & Optimized',
                    style: TextStyle(color: ObsidianUITheme.primaryAccent, fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                ),
                Row(
                  children: [
                    TextButton.icon(
                      onPressed: showSourceSelector,
                      icon: Icon(Icons.refresh, size: 16, color: ObsidianUITheme.primaryAccent),
                      label: Text('Retake', style: TextStyle(fontSize: 12, color: ObsidianUITheme.primaryAccent)),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton.icon(
                      onPressed: () => onChanged(null),
                      icon: const Icon(Icons.delete_outline, size: 16, color: ObsidianUITheme.errorRed),
                      label: const Text('Remove', style: TextStyle(fontSize: 12, color: ObsidianUITheme.errorRed)),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ] else ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 16.0, horizontal: 12.0),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.02),
                borderRadius: BorderRadius.circular(ObsidianTokens.radiusPill),
                border: Border.all(color: borderColor.withValues(alpha: 0.4)),
              ),
              child: Column(
                children: [
                  Icon(Icons.add_a_photo_outlined, size: 32, color: tertiaryTextColor),
                  const SizedBox(height: 6),
                  Text(
                    field.placeholder != null ? context.tr(field.placeholder!) : 'Attach robot photo (auto downscaled & cleaned)',
                    style: TextStyle(color: tertiaryTextColor, fontSize: 12.0),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      ElevatedButton.icon(
                        onPressed: () => pickPhoto(ImageSource.camera),
                        icon: const Icon(Icons.camera_alt, size: 16),
                        label: const Text('Camera', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: ObsidianUITheme.primaryAccent,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          elevation: 0,
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        onPressed: () => pickPhoto(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library, size: 16),
                        label: const Text('Gallery', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: primaryTextColor,
                          side: BorderSide(color: borderColor),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildGamepadBadge(String inputKey, {Color? color, String? labelPrefix}) {
    final activeProfile = GamepadService.instance.activeProfile;
    final badge = inputKey.contains('/')
        ? inputKey
            .split('/')
            .map((k) => GamepadService.getShortBadgeLabel(k, controllerType: activeProfile?.controllerType ?? 'xbox'))
            .join(' / ')
        : GamepadService.getShortBadgeLabel(inputKey, controllerType: activeProfile?.controllerType ?? 'xbox');
    final text = labelPrefix != null ? '$labelPrefix$badge' : badge;

    return Container(
      margin: const EdgeInsets.only(left: 6.0),
      padding: const EdgeInsets.symmetric(horizontal: 5.0, vertical: 1.5),
      decoration: BoxDecoration(
        color: (color ?? ObsidianUITheme.primaryAccent).withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(5.0),
        border: Border.all(
          color: (color ?? ObsidianUITheme.primaryAccent).withValues(alpha: 0.6),
          width: 1.0,
        ),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10.0,
          fontWeight: FontWeight.bold,
          color: color ?? ObsidianUITheme.primaryAccent,
        ),
      ),
    );
  }
}

class _ObsidianDynamicTextField extends StatefulWidget {
  final String fieldId;
  final String value;
  final int maxLines;
  final InputDecoration decoration;
  final TextStyle style;
  final ValueChanged<String> onChanged;

  const _ObsidianDynamicTextField({
    super.key,
    required this.fieldId,
    required this.value,
    this.maxLines = 1,
    required this.decoration,
    required this.style,
    required this.onChanged,
  });

  @override
  State<_ObsidianDynamicTextField> createState() => _ObsidianDynamicTextFieldState();
}

class _ObsidianDynamicTextFieldState extends State<_ObsidianDynamicTextField> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value);
    _focusNode = FocusNode();
  }

  @override
  void didUpdateWidget(covariant _ObsidianDynamicTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != _controller.text && !_focusNode.hasFocus) {
      _controller.text = widget.value;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: _controller,
      focusNode: _focusNode,
      maxLines: widget.maxLines,
      style: widget.style,
      decoration: widget.decoration,
      onChanged: widget.onChanged,
    );
  }
}
