import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:herculex/app/providers.dart';
import 'package:herculex/core/utils/units.dart';
import 'package:herculex/design_system/components/hx_frost.dart';
import 'package:herculex/design_system/components/hx_glass.dart';
import 'package:herculex/design_system/theme/haptics.dart';
import 'package:herculex/design_system/tokens/tokens.dart';
import 'package:herculex/features/measurements/domain/weigh_in.dart';
import 'package:herculex/features/measurements/presentation/weigh_in_extras.dart';
import 'package:intl/intl.dart' show DateFormat;

part 'weight_picker_sheet/_painter.part.dart';
part 'weight_picker_sheet/_title.part.dart';

/// Modal bottom sheet with an animated semicircular scale dial ("pol kroga tehtnice")
/// for logging bodyweight and the time it was taken, styled to match
/// Herculex's frosted glass design UI.
class WeightPickerSheet extends ConsumerStatefulWidget {
  final double? initialKg;
  final double? previousKg;
  final String? title;

  /// When an existing weigh-in was taken, to edit it; null starts on now.
  final DateTime? initialMeasuredAt;
  final bool allowPhotos; // false when correcting: no new photos to attach

  const WeightPickerSheet({
    super.key,
    this.initialKg,
    this.previousKg,
    this.title,
    this.initialMeasuredAt,
    this.allowPhotos = true,
  });

  /// Shows the weight picker sheet and returns the weigh-in (the weight in
  /// kilograms and when it was taken), or null if dismissed.
  static Future<WeighInInput?> show(
    BuildContext context, {
    double? initialKg,
    double? previousKg,
    String? title,
    DateTime? initialMeasuredAt,
    bool allowPhotos = true,
  }) {
    // A field left focused behind the sheet would take the keyboard back when
    // the sheet closes.
    FocusManager.instance.primaryFocus?.unfocus();
    return showModalBottomSheet<WeighInInput>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => WeightPickerSheet(
        initialKg: initialKg,
        previousKg: previousKg,
        title: title,
        initialMeasuredAt: initialMeasuredAt,
        allowPhotos: allowPhotos,
      ),
      // Swipe down and a tap outside close the sheet without a button.
    ).whenComplete(() => FocusManager.instance.primaryFocus?.unfocus());
  }

  @override
  ConsumerState<WeightPickerSheet> createState() => _WeightPickerSheetState();
}

class _WeightPickerSheetState extends ConsumerState<WeightPickerSheet>
    with TickerProviderStateMixin {
  late bool _isMetric;
  late double _currentDisplayWeight;
  double? _previousDisplayWeight;

  late AnimationController _entranceController;
  late Animation<double> _entranceAnimation;

  late AnimationController _stepController;
  late Animation<double> _stepAnimation;

  int _lastHapticTenth = 0;
  bool _isDragging = false;
  bool _isManualEditing = false;
  late TextEditingController _manualInputCtrl;
  final FocusNode _manualInputFocus = FocusNode();
  late final WeighInExtrasController _extras;

  double get _minWeight => _isMetric ? 20.0 : 45.0;
  double get _maxWeight => _isMetric ? 300.0 : 660.0;
  String get _unitSuffix => _isMetric ? 'kg' : 'lb';

  @override
  void initState() {
    super.initState();
    final fmt = ref.read(weightFormatProvider);
    _isMetric = fmt.isMetric;
    _extras = WeighInExtrasController(
      widget.initialMeasuredAt ?? ref.read(clockProvider).now(),
    );

    final targetKg = widget.initialKg ?? 75.0;
    _currentDisplayWeight = _toDisplay(targetKg).clamp(_minWeight, _maxWeight);
    if (widget.previousKg != null) {
      _previousDisplayWeight = _toDisplay(widget.previousKg!);
    }

    _lastHapticTenth = (_currentDisplayWeight * 10).round();
    _manualInputCtrl = TextEditingController(
      text: _currentDisplayWeight.toStringAsFixed(1),
    );

    // Entrance animation: dial spins smoothly up into position like an analog scale
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );

    final startWeight = (_currentDisplayWeight - (_isMetric ? 7.0 : 15.0))
        .clamp(_minWeight, _maxWeight);

    _entranceAnimation =
        Tween<double>(begin: startWeight, end: _currentDisplayWeight).animate(
          CurvedAnimation(
            parent: _entranceController,
            curve: Curves.easeOutCubic,
          ),
        )..addListener(() {
          if (_entranceController.isAnimating) {
            _updateWeightFromAnimation(_entranceAnimation.value);
          }
        });

    _stepController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );

    _entranceController.forward();
  }

  @override
  void dispose() {
    _entranceController.dispose();
    _stepController.dispose();
    _manualInputCtrl.dispose();
    _manualInputFocus.dispose();
    _extras.dispose();
    super.dispose();
  }

  double _toDisplay(double kg) => _isMetric ? kg : Units.kgToLb(kg);
  double _toKg(double display) => _isMetric ? display : Units.lbToKg(display);

  /// The typed weight, if it is one in range. Many number pads have a decimal
  /// comma.
  double? get _typedWeight {
    final parsed = double.tryParse(
      _manualInputCtrl.text.trim().replaceAll(',', '.'),
    );
    if (parsed == null || parsed < _minWeight || parsed > _maxWeight) {
      return null;
    }
    return parsed;
  }

  /// The weight the Save button names: what is being typed, else the dial's.
  double get _weightToSave {
    final typed = _isManualEditing ? _typedWeight : null;
    return ((typed ?? _currentDisplayWeight) * 10).round() / 10.0;
  }

  /// Releases the number pad before the sheet goes, so it does not stay up.
  void _close([WeighInInput? result]) {
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).pop(result);
  }

  void _updateWeightFromAnimation(double value) {
    final clamped = value.clamp(_minWeight, _maxWeight);
    final tenth = (clamped * 10).round();
    if (tenth != _lastHapticTenth) {
      _lastHapticTenth = tenth;
      Haptics.selection();
    }
    setState(() => _currentDisplayWeight = clamped);
  }

  /// The step buttons, the dial and "Reset to last" work on the dial's value,
  /// so they take over what was typed so far and close the field.
  void _leaveTyping() {
    if (!_isManualEditing) return;
    setState(() {
      _currentDisplayWeight = _typedWeight ?? _currentDisplayWeight;
      _isManualEditing = false;
    });
    _manualInputFocus.unfocus();
  }

  void _onDragStart(DragStartDetails details) {
    _leaveTyping();
    _entranceController.stop();
    _stepController.stop();
    _isDragging = true;
  }

  void _onDragUpdate(DragUpdateDetails details) {
    final deltaWeight = -details.delta.dx / 22.0;
    final newWeight = (_currentDisplayWeight + deltaWeight).clamp(
      _minWeight,
      _maxWeight,
    );
    final tenth = (newWeight * 10).round();
    if (tenth != _lastHapticTenth) {
      _lastHapticTenth = tenth;
      Haptics.selection();
    }
    setState(() => _currentDisplayWeight = newWeight);
  }

  void _onDragEnd(DragEndDetails details) {
    _isDragging = false;
    final velocity = details.primaryVelocity ?? 0;
    if (velocity.abs() > 300) {
      final flingDelta = (-velocity / 600.0).clamp(-8.0, 8.0);
      _animateToWeight(_currentDisplayWeight + flingDelta, durationMs: 400);
    } else {
      final snapped = ((_currentDisplayWeight * 10).round()) / 10.0;
      _animateToWeight(snapped, durationMs: 150);
    }
  }

  void _animateToWeight(double target, {int durationMs = 220}) {
    _entranceController.stop();
    _stepController.stop();

    final clamped = target.clamp(_minWeight, _maxWeight);
    final rounded = ((clamped * 10).round()) / 10.0;

    _stepController.duration = Duration(milliseconds: durationMs);
    _stepAnimation =
        Tween<double>(begin: _currentDisplayWeight, end: rounded).animate(
          CurvedAnimation(parent: _stepController, curve: Curves.easeOutCubic),
        )..addListener(() {
          if (_stepController.isAnimating) {
            _updateWeightFromAnimation(_stepAnimation.value);
          }
        });

    _stepController.forward(from: 0);
  }

  void _adjustBy(double delta) {
    _leaveTyping();
    Haptics.light();
    _animateToWeight(_currentDisplayWeight + delta);
  }

  void _toggleUnit() {
    Haptics.selection();
    _entranceController.stop();
    _stepController.stop();

    setState(() {
      if (_isManualEditing) _currentDisplayWeight = _weightToSave;
      if (_isMetric) {
        _isMetric = false;
        _currentDisplayWeight = Units.kgToLb(
          _currentDisplayWeight,
        ).clamp(_minWeight, _maxWeight);
        if (_previousDisplayWeight != null) {
          _previousDisplayWeight = Units.kgToLb(_previousDisplayWeight!);
        }
      } else {
        _isMetric = true;
        _currentDisplayWeight = Units.lbToKg(
          _currentDisplayWeight,
        ).clamp(_minWeight, _maxWeight);
        if (_previousDisplayWeight != null) {
          _previousDisplayWeight = Units.lbToKg(_previousDisplayWeight!);
        }
      }
      _lastHapticTenth = (_currentDisplayWeight * 10).round();
      _manualInputCtrl.text = _currentDisplayWeight.toStringAsFixed(1);
    });
  }

  void _commitManualInput() {
    final typed = _typedWeight;
    if (typed != null) _animateToWeight(typed);
    setState(() => _isManualEditing = false);
    FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final hx = context.hx;
    final bottomPadding = MediaQuery.of(context).padding.bottom + HxSpace.x3;
    final keyboardHeight = MediaQuery.viewInsetsOf(context).bottom;
    final currentRounded = ((_currentDisplayWeight * 10).round()) / 10.0;
    final weightToSave = _weightToSave;

    final sheet = ClipRRect(
      borderRadius: HxRadius.sheetTop,
      child: HxFrost(
        sigma: 20,
        child: Container(
          decoration: BoxDecoration(
            color: HxFrost.fill(
              context,
              hx.surfaceContainer,
              alpha: hx.isDark ? 0.88 : 0.94,
            ),
            borderRadius: HxRadius.sheetTop,
            border: Border(
              top: BorderSide(
                color: hx.glassBorder.withValues(alpha: hx.isDark ? 0.6 : 0.9),
                width: 1.2,
              ),
            ),
          ),
          child: SafeArea(
            top: false,
            // Scrolls only when the number pad leaves too little room; the
            // buttons at the bottom stay in view.
            child: SingleChildScrollView(
              reverse: true,
              padding: EdgeInsets.only(bottom: bottomPadding),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    margin: const EdgeInsets.only(top: 12, bottom: 6),
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: hx.outlineVariant.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 6, 16, 6),
                    child: Row(
                      children: [
                        HxGlass(
                          shape: BoxShape.circle,
                          padding: const EdgeInsets.all(8),
                          fill: hx.primary.withValues(alpha: 0.12),
                          borderColor: hx.primary.withValues(alpha: 0.25),
                          child: Icon(
                            Icons.monitor_weight_outlined,
                            size: 18,
                            color: hx.primary,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _SheetTitle(
                            title: widget.title ?? 'Log weight',
                            when: _extras,
                          ),
                        ),
                        InkWell(
                          onTap: _toggleUnit,
                          borderRadius: BorderRadius.circular(16),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: hx.surfaceVariant.withValues(alpha: 0.5),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: hx.outlineVariant.withValues(alpha: 0.5),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _unitSuffix.toUpperCase(),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: hx.primary,
                                  ),
                                ),
                                const SizedBox(width: 2),
                                Icon(
                                  Icons.swap_horiz_rounded,
                                  size: 14,
                                  color: hx.secondary,
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          icon: Icon(
                            Icons.close_rounded,
                            color: hx.onSurfaceVariant,
                            size: 20,
                          ),
                          onPressed: _close,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final dialWidth = math.min(constraints.maxWidth, 360.0);
                      const dialHeight = 205.0;

                      return GestureDetector(
                        onHorizontalDragStart: _onDragStart,
                        onHorizontalDragUpdate: _onDragUpdate,
                        onHorizontalDragEnd: _onDragEnd,
                        behavior: HitTestBehavior.opaque,
                        child: SizedBox(
                          width: dialWidth,
                          height: dialHeight,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              CustomPaint(
                                size: Size(dialWidth, dialHeight),
                                painter: _ScaleSemicirclePainter(
                                  currentWeight: _currentDisplayWeight,
                                  isMetric: _isMetric,
                                  primaryColor: hx.primary,
                                  pipColor: context.hxSwap(
                                    Colors.white,
                                    (hx) => hx.onPrimary,
                                  ),
                                  onSurface: hx.onSurface,
                                  outline: hx.outline,
                                  glassBorder: hx.glassBorder,
                                  isDragging: _isDragging,
                                ),
                              ),
                              Positioned(
                                top: 84,
                                child: _isManualEditing
                                    ? _ManualWeightInput(
                                        controller: _manualInputCtrl,
                                        focusNode: _manualInputFocus,
                                        unitSuffix: _unitSuffix,
                                        onSubmitted: _commitManualInput,
                                        onChanged: () => setState(() {}),
                                      )
                                    : _DigitalReadoutBadge(
                                        currentRounded: currentRounded,
                                        unitSuffix: _unitSuffix,
                                        previousDisplayWeight:
                                            _previousDisplayWeight,
                                        onTap: () {
                                          setState(() {
                                            _isManualEditing = true;
                                            _manualInputCtrl.text =
                                                currentRounded.toStringAsFixed(
                                                  1,
                                                );
                                          });
                                          _manualInputFocus.requestFocus();
                                        },
                                      ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _FrostedStepButton(
                          label: '-1.0',
                          onTap: () => _adjustBy(-1.0),
                        ),
                        const SizedBox(width: 10),
                        _FrostedStepButton(
                          label: '-0.1',
                          onTap: () => _adjustBy(-0.1),
                        ),
                        const SizedBox(width: 14),
                        _FrostedStepButton(
                          label: '+0.1',
                          onTap: () => _adjustBy(0.1),
                        ),
                        const SizedBox(width: 10),
                        _FrostedStepButton(
                          label: '+1.0',
                          onTap: () => _adjustBy(1.0),
                        ),
                      ],
                    ),
                  ),
                  if (widget.previousKg != null) ...[
                    const SizedBox(height: 12),
                    InkWell(
                      onTap: () {
                        _leaveTyping();
                        Haptics.selection();
                        _animateToWeight(_toDisplay(widget.previousKg!));
                      },
                      borderRadius: BorderRadius.circular(14),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        child: Text(
                          'Reset to last: ${_toDisplay(widget.previousKg!).toStringAsFixed(1)} $_unitSuffix',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: hx.secondary,
                            decoration: TextDecoration.underline,
                            decorationStyle: TextDecorationStyle.dotted,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  WeighInExtras(
                    controller: _extras,
                    now: ref.read(clockProvider).now,
                    showPhotos: widget.allowPhotos,
                  ),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _close,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: hx.onSurface,
                              padding: const EdgeInsets.symmetric(vertical: 15),
                              side: BorderSide(
                                color: hx.outlineVariant.withValues(alpha: 0.6),
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                              ),
                            ),
                            child: const Text('Cancel'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: FilledButton.icon(
                            onPressed: () {
                              Haptics.medium();
                              _close(_extras.toInput(_toKg(weightToSave)));
                            },
                            icon: const Icon(Icons.check_rounded, size: 20),
                            label: Text(
                              'Save ${weightToSave.toStringAsFixed(1)} $_unitSuffix',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: hx.primary,
                              foregroundColor: hx.onPrimary,
                              padding: const EdgeInsets.symmetric(vertical: 15),
                              elevation: 2,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    return Padding(
      padding: EdgeInsets.only(bottom: keyboardHeight),
      child: sheet,
    );
  }
}
