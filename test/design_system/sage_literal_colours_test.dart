import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Files the Sage pass has cleared of hard-coded colours. A literal that comes
/// back fails here: route it through `hxSwap` / `hxInk`, or, when the colour is
/// meant to be the same in every design, mark it `// fixed-colour: <reason>`
/// (or wrap a block in `// fixed-colour-start: <reason>` / `-end`).
const List<String> swept = [
  'lib/design_system/components/hx_frost.dart',
  'lib/features/workouts/presentation/widgets/live_workout_banner.dart',
  // Sleep
  'lib/features/sleep/presentation/sheets/manual_sleep_entry_sheet.dart',
  'lib/features/sleep/presentation/widgets/sleep_lifting_correlation_chart.dart',
  'lib/features/sleep/presentation/widgets/sleep_weightlifting_impact_card.dart',
  // Log weight and measurements
  'lib/features/measurements/presentation/body_fat_ai_dialog.dart',
  'lib/features/measurements/presentation/measurements_view.dart',
  'lib/features/measurements/presentation/metric_detail_view.dart',
  'lib/features/measurements/presentation/weigh_in_extras.dart',
  'lib/features/measurements/presentation/weight_picker_sheet/_painter.part.dart',
  // Rambler
  'lib/features/nutrition/presentation/dialogs/rambler_food_dialog.dart',
  'lib/features/nutrition/presentation/dialogs/rambler_recipe_dialog.dart',
  'lib/features/nutrition/presentation/widgets/rambler_recipe_input_section.dart',
  'lib/features/nutrition/presentation/widgets/rambler_recipe_item_card.dart',
  // Rambler (split out of the recipe dialog)
  'lib/features/nutrition/presentation/dialogs/rambler_recipe_dialog/_bottom_bar.part.dart',
  // Nutrition
  'lib/features/nutrition/presentation/dialogs/barcode_product_review_dialog.dart',
  'lib/features/nutrition/presentation/dialogs/gemini_photo_analysis_dialog.dart',
  'lib/features/nutrition/presentation/dialogs/label_capture_dialog.dart',
  'lib/features/nutrition/presentation/sheets/custom_food_form_sheet.dart',
  'lib/features/nutrition/presentation/sheets/food_picker_sheet.dart',
  'lib/features/nutrition/presentation/sheets/log_entry_sheet.dart',
  'lib/features/nutrition/presentation/sheets/serving_size_picker_sheet.dart',
  'lib/features/nutrition/presentation/views/barcode_scanner_view.dart',
  'lib/features/nutrition/presentation/views/calorie_meal_goals_view.dart',
  'lib/features/nutrition/presentation/views/goals_view.dart',
  'lib/features/nutrition/presentation/views/nutrient_overview_view.dart',
  'lib/features/nutrition/presentation/views/nutrition_targets_view.dart',
  'lib/features/nutrition/presentation/views/nutrition_view.dart',
  'lib/features/nutrition/presentation/views/recipe_builder_view.dart',
  'lib/features/nutrition/presentation/widgets/food_nutrition_gradient.dart',
  'lib/features/nutrition/presentation/widgets/gemini_photo_panels.dart',
  'lib/features/nutrition/presentation/widgets/macro_chart.dart',
  // Workouts, while logging
  'lib/features/workouts/presentation/dialogs/full_screen_rpe_picker.dart',
  'lib/features/workouts/presentation/sheets/duration_wheel_sheet.dart',
  'lib/features/workouts/presentation/sheets/media_controls_sheet.dart',
  'lib/features/workouts/presentation/sheets/plate_calculator_sheet.dart',
  'lib/features/workouts/presentation/views/active_workout_view/_controls.part.dart',
  'lib/features/workouts/presentation/views/active_workout_view/_exercise_group.part.dart',
  'lib/features/workouts/presentation/views/dynamic_workout_view/_exercise_page.part.dart',
  'lib/features/workouts/presentation/views/dynamic_workout_view/_set_extras.part.dart',
  'lib/features/workouts/presentation/views/dynamic_workout_view/_set_headline.part.dart',
  'lib/features/workouts/presentation/views/full_screen_rest_timer_view/_pieces.part.dart',
  'lib/features/workouts/presentation/widgets/active_exercise_card.dart',
  'lib/features/workouts/presentation/widgets/fullscreen_workout_kit.dart',
  'lib/features/workouts/presentation/widgets/mini_workout_sparkles.dart',
  'lib/features/workouts/presentation/widgets/rest_timer_banner.dart',
  'lib/features/workouts/presentation/widgets/set_type_menu.dart',
  // Split out of the pickers
  'lib/features/workouts/presentation/dialogs/full_screen_rpe_picker/_scale.part.dart',
  'lib/features/workouts/presentation/sheets/duration_wheel_sheet/_dial_painter.part.dart',
  // Workouts, planning and history
  'lib/features/workouts/presentation/dialogs/exercise_ai_scan_dialog.dart',
  'lib/features/workouts/presentation/sheets/accessory_tray_sheet.dart',
  'lib/features/workouts/presentation/sheets/equipment_variant_sheet.dart',
  'lib/features/workouts/presentation/sheets/exercise_affinity_sheet.dart',
  'lib/features/workouts/presentation/sheets/exercise_picker_sheet.dart',
  'lib/features/workouts/presentation/sheets/progression_override_sheet.dart',
  'lib/features/workouts/presentation/sheets/reorder_exercises_sheet.dart',
  'lib/features/workouts/presentation/sheets/smart_substitution_sheet.dart',
  'lib/features/workouts/presentation/views/custom_exercise_builder_view.dart',
  'lib/features/workouts/presentation/views/set_types_guide_view.dart',
  'lib/features/workouts/presentation/widgets/equipment_icon.dart',
  'lib/features/workouts/presentation/widgets/exercise_artwork.dart',
  'lib/features/workouts/presentation/views/micro_workouts_view.dart',
  'lib/features/workouts/presentation/views/template_builder_view.dart',
  'lib/features/workouts/presentation/views/templates_view.dart',
  'lib/features/workouts/presentation/views/workout_history_view.dart',
  'lib/features/workouts/presentation/views/workouts_view.dart',
  'lib/features/workouts/presentation/views/workout_finish_view/_cards.part.dart',
  'lib/features/workouts/presentation/views/workout_finish_view/_photo.part.dart',
  'lib/features/workouts/presentation/views/workout_finish_view/_share.part.dart',
  // Profile
  'lib/features/profile/presentation/custom_foods_view.dart',
  'lib/features/profile/presentation/custom_recipes_view.dart',
  'lib/features/profile/presentation/dream_physique_view/_parts.part.dart',
  'lib/features/profile/presentation/dream_physique_view/_results.part.dart',
  'lib/features/profile/presentation/dream_physique_view/_setup.part.dart',
  'lib/features/profile/presentation/profile_view/_identity.part.dart',
  'lib/features/profile/presentation/profile_view/_target_cards.part.dart',
  'lib/features/profile/presentation/profile_view/_body.part.dart',
  'lib/features/profile/presentation/widgets/greek_avatar_badge.dart',
  'lib/features/profile/presentation/widgets/greek_avatar_picker_sheet.dart',
  'lib/features/profile/presentation/widgets/sync_status_badge.dart',
  // Home cards
  'lib/features/analytics/presentation/widgets/muscle_recovery_row.dart',
  'lib/features/dashboard/presentation/widgets/block_figure.dart',
  'lib/features/dashboard/presentation/widgets/calendar_day_details.dart',
  'lib/features/dashboard/presentation/widgets/cycle_focus_card.dart',
  'lib/features/dashboard/presentation/widgets/dashboard_shared.dart',
  'lib/features/dashboard/presentation/widgets/fasting_timer_card.dart',
  'lib/features/dashboard/presentation/widgets/home_greeting_card.dart',
  'lib/features/dashboard/presentation/widgets/home_today_tiles.dart',
  'lib/features/dashboard/presentation/widgets/latest_prs_card.dart',
  'lib/features/dashboard/presentation/widgets/macro_grid.dart',
  'lib/features/dashboard/presentation/widgets/mini_workouts_card.dart',
  'lib/features/dashboard/presentation/widgets/quick_scan_card.dart',
  'lib/features/dashboard/presentation/widgets/recovery_cards.dart',
  'lib/features/dashboard/presentation/widgets/remaining_calories_card.dart',
  'lib/features/dashboard/presentation/widgets/sleep_steps_cards.dart',
  'lib/features/dashboard/presentation/widgets/smart_workout_launcher_card.dart',
  'lib/features/dashboard/presentation/widgets/streak_cards.dart',
  'lib/features/dashboard/presentation/widgets/trend_cards.dart',
  'lib/features/dashboard/presentation/widgets/weekly_volume_card.dart',
  'lib/features/dashboard/presentation/widgets/workout_calendar_card.dart',
  'lib/features/labs/presentation/labs_view.dart',
  'lib/features/supplements/presentation/supplement_tracker_widget.dart',
  // Banner cards above the Home grid
  'lib/design_system/components/hx_tint.dart',
  'lib/features/analytics/presentation/widgets/insights_entry_card.dart',
  'lib/features/coach/presentation/widgets/coach_line_card.dart',
  'lib/features/coach/presentation/widgets/coach_look.dart',
  'lib/features/sleep/presentation/widgets/sleep_check_in_card.dart',
  'lib/features/training_coaching/presentation/widgets/training_coaching_panel.dart',
  'lib/features/weekly_report/presentation/widgets/weekly_report_ready_card.dart',
  'lib/features/workout_import/presentation/missed_workout_card.dart',
  // The whole Sleep page
  'lib/features/sleep/presentation/widgets/sleep_apply_to_workout.dart',
  'lib/features/sleep/presentation/widgets/sleep_bedtime_chart.dart',
  'lib/features/sleep/presentation/widgets/sleep_breathing_guide.dart',
  'lib/features/sleep/presentation/widgets/sleep_card_block.dart',
  'lib/features/sleep/presentation/widgets/sleep_check_in_result.dart',
  'lib/features/sleep/presentation/widgets/sleep_chip.dart',
  'lib/features/sleep/presentation/widgets/sleep_coach_card.dart',
  'lib/features/sleep/presentation/widgets/sleep_cycle_waves.dart',
  'lib/features/sleep/presentation/widgets/sleep_debt_card.dart',
  'lib/features/sleep/presentation/widgets/sleep_evening_tags_row.dart',
  'lib/features/sleep/presentation/widgets/sleep_gradient_trend_chart.dart',
  'lib/features/sleep/presentation/widgets/sleep_hrv_explainer.dart',
  'lib/features/sleep/presentation/widgets/sleep_hrv_trend_card.dart',
  'lib/features/sleep/presentation/widgets/sleep_insights_section.dart',
  'lib/features/sleep/presentation/widgets/sleep_metric_bars_card.dart',
  'lib/features/sleep/presentation/widgets/sleep_mood_face.dart',
  'lib/features/sleep/presentation/widgets/sleep_night_bars_card.dart',
  'lib/features/sleep/presentation/widgets/sleep_patterns_card.dart',
  'lib/features/sleep/presentation/widgets/sleep_rhythm_card.dart',
  'lib/features/sleep/presentation/widgets/sleep_ring.dart',
  'lib/features/sleep/presentation/widgets/sleep_section_title.dart',
  'lib/features/sleep/presentation/widgets/sleep_sets_swap.dart',
  'lib/features/sleep/presentation/widgets/sleep_stage_tiles.dart',
  'lib/features/sleep/presentation/widgets/sleep_summary_card.dart',
  'lib/features/sleep/presentation/widgets/sleep_timeline_card.dart',
  'lib/features/sleep/presentation/widgets/sleep_today_card.dart',
  'lib/features/sleep/presentation/widgets/sleep_tonight_outlook_card.dart',
  'lib/features/sleep/presentation/widgets/sleep_training_meter_card.dart',
  'lib/features/sleep/presentation/widgets/sleep_vitals_card.dart',
  'lib/features/sleep/presentation/widgets/sleep_wake_alarm_card.dart',
  'lib/features/sleep/presentation/widgets/sleep_wake_pattern_card.dart',
  'lib/features/sleep/presentation/widgets/sleep_week_average_card.dart',
  'lib/features/sleep/presentation/widgets/sleep_week_strip.dart',
  'lib/features/sleep/presentation/views/sleep_tracking_view.dart',
  'lib/features/sleep/presentation/views/sleep_tracking_view/_affects_cards.part.dart',
  'lib/features/sleep/presentation/views/sleep_tracking_view/_body_cards.part.dart',
  'lib/features/sleep/presentation/views/sleep_tracking_view/_chrome.part.dart',
  'lib/features/sleep/presentation/views/sleep_tracking_view/_last_night_cards.part.dart',
  'lib/features/sleep/presentation/views/sleep_tracking_view/_night.part.dart',
  'lib/features/sleep/presentation/views/sleep_tracking_view/_week_cards.part.dart',
  // Insights
  'lib/features/analytics/presentation/views/insights_trends_view/_correlation_cards.part.dart',
  'lib/features/analytics/presentation/views/insights_trends_view/_training_cards.part.dart',
  'lib/features/analytics/presentation/views/insights_trends_view/_week_hero.part.dart',
  'lib/features/analytics/presentation/widgets/cns_recovery_cards.dart',
  'lib/features/analytics/presentation/views/muscle_volume_detail_view.dart',
  'lib/features/analytics/presentation/views/insights_view.dart',
  'lib/features/analytics/presentation/views/insights_trends_view.dart',
  'lib/features/analytics/presentation/widgets/brief_action_button.dart',
  'lib/features/analytics/presentation/widgets/brief_calls_card.dart',
  'lib/features/analytics/presentation/widgets/brief_hero_card.dart',
  'lib/features/analytics/presentation/widgets/brief_trend_rows.dart',
  'lib/features/analytics/presentation/widgets/brief_wins_card.dart',
  'lib/features/analytics/presentation/widgets/trend_detail.dart',
  'lib/features/analytics/presentation/widgets/trend_chart.dart',
  'lib/features/analytics/presentation/widgets/insight_note_card.dart',
  'lib/features/analytics/presentation/sheets/insight_explain_sheet.dart',
  'lib/features/analytics/presentation/widgets/insight_sections.dart',
  'lib/features/analytics/presentation/widgets/insight_floor.dart',
  // Review fixes
  'lib/design_system/components/premium_button.dart',
  // Health
  'lib/features/health/presentation/cycle_tracking_view.dart',
  'lib/features/health/presentation/health_integrations_view.dart',
  'lib/features/health/presentation/health_platform_detail_view.dart',
  // Gym Buddy
  'lib/features/buddy/presentation/buddy_join_scanner_view.dart',
  'lib/features/buddy/presentation/buddy_presence_bar.dart',
  'lib/features/buddy/presentation/buddy_share_sheet.dart',
  'lib/features/buddy/presentation/gym_buddy_hub_view.dart',
  // Fasting
  'lib/features/fasting/presentation/end_fast_dialog.dart',
  'lib/features/fasting/presentation/fasting_food_log_dialog.dart',
  'lib/features/fasting/presentation/fasting_schedule_view.dart',
  'lib/features/fasting/presentation/widgets/active_fast_panel.dart',
  'lib/features/fasting/presentation/widgets/fast_detail_bits.dart',
  'lib/features/fasting/presentation/widgets/fasting_history.dart',
  'lib/features/fasting/presentation/widgets/fasting_plan_picker_sheet.dart',
  'lib/features/fasting/presentation/widgets/fasting_schedule_editor_sheet.dart',
  // Programs, recovery and workout scan
  'lib/features/programs/presentation/sheets/day_detail_sheet.dart',
  'lib/features/programs/presentation/sheets/rotation_pool_sheet.dart',
  'lib/features/programs/presentation/views/block_builder_view/shared_helpers.part.dart',
  'lib/features/programs/presentation/views/block_builder_view/step_schedule_preview.part.dart',
  'lib/features/programs/presentation/views/program_marketplace_view.dart',
  'lib/features/programs/presentation/views/rotation_pools_view.dart',
  'lib/features/programs/presentation/views/training_blocks_view.dart',
  'lib/features/programs/presentation/widgets/day_column_card.dart',
  'lib/features/programs/presentation/widgets/month_calendar.dart',
  'lib/features/programs/presentation/widgets/program_personalization_card.dart',
  'lib/features/programs/presentation/widgets/session_tile.dart',
  'lib/features/recovery/presentation/widgets/recovery_header_card.dart',
  'lib/features/workout_scan/presentation/scan_photos_panel.dart',
  // Workout report
  'lib/features/workout_report/presentation/workout_effort_card.dart',
  'lib/features/workout_report/presentation/workout_report_card.dart',
  'lib/features/workout_report/presentation/workout_report_details.dart',
  // Steps
  'lib/features/steps/presentation/sheets/manual_step_entry_sheet.dart',
  'lib/features/steps/presentation/views/steps_tracking_view.dart',
  'lib/features/steps/presentation/widgets/step_gradient_trend_chart.dart',
  'lib/features/steps/presentation/widgets/step_hero_progress_ring.dart',
  'lib/features/steps/presentation/widgets/step_hourly_bar_chart.dart',
  'lib/features/steps/presentation/widgets/step_lifting_correlation_chart.dart',
  'lib/features/steps/presentation/widgets/step_weightlifting_impact_card.dart',
  // Supplements
  'lib/features/supplements/presentation/supplement_edit_sheet.dart',
  'lib/features/supplements/presentation/supplement_nutrients_sheet.dart',
  'lib/features/supplements/presentation/supplement_picker_sheet.dart',
  'lib/features/supplements/presentation/supplement_tracker_widget.dart',
  'lib/features/supplements/presentation/supplements_view.dart',
];

final _literal = RegExp(
  r'(?<![A-Za-z0-9_])(Color\(0x|Color\.from(ARGB|RGBO)\(|Colors\.(?!transparent)[a-zA-Z])',
);

/// `"<line>: <code>"` for every literal colour in [source] with no excuse.
List<String> unswept(String source) {
  final lines = source.split('\n');
  final found = <String>[];
  var fixedBlock = false;
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (line.contains('// fixed-colour-start:')) fixedBlock = true;
    if (line.contains('// fixed-colour-end')) {
      fixedBlock = false;
      continue;
    }
    if (fixedBlock || line.trimLeft().startsWith('//')) continue;
    if (line.contains('// fixed-colour:')) continue;
    if (i > 0 && lines[i - 1].contains('// fixed-colour:')) continue;
    final window = lines.sublist(i < 3 ? 0 : i - 3, i + 1);
    if (window.any((l) => l.contains('hxSwap(') || l.contains('hxInk('))) {
      continue;
    }
    for (final _ in _literal.allMatches(line)) {
      found.add('${i + 1}: ${line.trim()}');
    }
  }
  return found;
}

void main() {
  test('flags a bare literal', () {
    expect(unswept('color: Colors.white,'), hasLength(1));
    expect(unswept('color: const Color(0xFF000000),'), hasLength(1));
    expect(unswept('color: Color.fromRGBO(0, 0, 0, 1),'), hasLength(1));
  });

  test('ignores AppColors and transparent', () {
    expect(unswept('color: AppColors.primary,'), isEmpty);
    expect(unswept('color: Colors.transparent,'), isEmpty);
  });

  test('excuses a comment line', () {
    expect(unswept('  // was Colors.white'), isEmpty);
  });

  test('excuses a swap on the line or up to three above', () {
    expect(unswept('c: context.hxInk(Colors.amber),'), isEmpty);
    expect(
      unswept('c: context.hxSwap(\n\n\n  Colors.white, (hx) => hx.onPrimary)'),
      isEmpty,
    );
    expect(
      unswept('c: context.hxSwap(\n\n\n\n  Colors.white, (hx) => hx.x)'),
      hasLength(1),
    );
  });

  test('excuses a marked line or the line below the marker', () {
    expect(unswept('c: Colors.black, // fixed-colour: scrim'), isEmpty);
    expect(unswept('// fixed-colour: scrim\nc: Colors.black,'), isEmpty);
    expect(
      unswept('// fixed-colour: scrim\nc: Colors.black,\nd: Colors.white,'),
      hasLength(1),
    );
  });

  test('excuses a marked block and nothing after it', () {
    expect(
      unswept(
        '// fixed-colour-start: plates\na: Colors.red,\n\n'
        'b: Colors.blue,\n// fixed-colour-end\nc: Colors.green,',
      ),
      ['6: c: Colors.green,'],
    );
  });

  test('swept files stay clean', () {
    for (final path in swept) {
      expect(unswept(File(path).readAsStringSync()), isEmpty, reason: path);
    }
  });

  // Dark ink on a success fill reads in Standard, not on Sage's forest green.
  // It is a named constant, so the literal scan above cannot see it.
  test('the finish button ink is swapped in sage', () {
    final found = <String>[];
    for (final file in Directory('lib/features').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final lines = file.readAsStringSync().split('\n');
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i].trimLeft();
        if (!line.contains('successInk')) continue;
        if (line.startsWith('//') || line.startsWith('const successInk')) {
          continue;
        }
        final window = lines.sublist(i < 3 ? 0 : i - 3, i + 1);
        if (window.any((l) => l.contains('hxSwap('))) continue;
        found.add('${file.path}:${i + 1}');
      }
    }
    expect(found, isEmpty);
  });
}
