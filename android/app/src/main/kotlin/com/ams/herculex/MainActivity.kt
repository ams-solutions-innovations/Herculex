package com.ams.herculex

import android.content.ComponentName
import android.content.Intent
import android.util.Log
import androidx.lifecycle.lifecycleScope
import com.ams.herculex.bubble.WorkoutBubbleController
import com.ams.herculex.sync.MobileWearSyncManager
import com.google.android.gms.wearable.PutDataMapRequest
import com.google.android.gms.wearable.Wearable
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject

// The `health` plugin registers its Health Connect permission launcher via
// registerForActivityResult, which requires a FragmentActivity host to work
// reliably through the full activity lifecycle. Plain FlutterActivity leaves
// that launcher unregistered (native log: "Permission launcher not found"),
// which silently fails every permission request/toggle.
class MainActivity : FlutterFragmentActivity() {

    private val wearChannel = "com.example.herculex/wear"
    private val widgetChannel = "com.ams.herculex/widget"
    private val bubbleChannel = "com.ams.herculex/workout_bubble"
    private var methodChannel: MethodChannel? = null
    private var bubbleMethodChannel: MethodChannel? = null
    private val wearSyncManager by lazy { MobileWearSyncManager(applicationContext) }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        dartWidgetReady = false

        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, wearChannel)
        methodChannel = channel

        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "syncMacros" -> {
                    val calories = call.argument<Int>("calories") ?: 0
                    val protein  = call.argument<Int>("protein") ?: 0
                    val carbs    = call.argument<Int>("carbs") ?: 0
                    val fats     = call.argument<Int>("fats") ?: 0
                    val fasting  = call.argument<String>("fasting") ?: "0h 0m"
                    val weeklyTonnage = call.argument<Double>("weekly_tonnage") ?: 0.0
                    val weeklySets = call.argument<Int>("weekly_sets") ?: 0
                    val weeklyVolumeJson = call.argument<String>("weekly_volume_json") ?: "[]"
                    val nutrientTrendsJson = call.argument<String>("nutrient_trends_json") ?: "[]"
                    val calorieGoal = call.argument<Int>("calorie_goal") ?: 2000
                    val proteinGoal = call.argument<Int>("protein_goal") ?: 150
                    val carbsGoal   = call.argument<Int>("carbs_goal") ?: 200
                    val fatGoal     = call.argument<Int>("fat_goal") ?: 65
                    val waterGoal   = call.argument<Int>("water_goal") ?: 2000
                    val waterMl     = call.argument<Int>("water_ml") ?: 0
                    val day         = call.argument<String>("day")
                    syncMacrosToWear(calories, protein, carbs, fats, fasting, weeklyTonnage, weeklySets, weeklyVolumeJson, nutrientTrendsJson, calorieGoal, proteinGoal, carbsGoal, fatGoal, waterGoal, waterMl, day)
                    result.success(null)
                }
                "syncCnsToWear" -> {
                    val readinessPct = call.argument<Int>("readiness_pct") ?: 100
                    val status = call.argument<String>("status") ?: "FRESH"
                    syncCnsToWear(readinessPct, status)
                    result.success(null)
                }
                "syncFastingSnapshot" -> {
                    val fastingJson = call.argument<String>("fasting_json") ?: ""
                    syncFastingSnapshotToWear(fastingJson)
                    result.success(null)
                }
                "syncWorkouts" -> {
                    val workoutsJson = call.argument<String>("workouts_json") ?: ""
                    syncWorkoutsToWear(workoutsJson)
                    result.success(null)
                }
                "syncCatalog" -> {
                    val catalogJson = call.argument<String>("catalog_json") ?: ""
                    syncCatalogToWear(catalogJson)
                    result.success(null)
                }
                "syncQuickAddFoods" -> {
                    val quickAddJson = call.argument<String>("quickadd_json") ?: ""
                    syncQuickAddFoodsToWear(quickAddJson)
                    result.success(null)
                }
                "syncActiveSession" -> {
                    val sessionJson = call.argument<String>("session_json") ?: ""
                    val isStart     = call.argument<Boolean>("is_start") ?: false
                    syncActiveSessionToWear(sessionJson, isStart)
                    result.success(null)
                }
                "endWorkoutOnWatch" -> {
                    val entityId = call.argument<String>("entity_id").orEmpty()
                    endWorkoutOnWear(entityId, call.argument<String>("outcome").orEmpty())
                    result.success(null)
                }
                "checkPendingWatchWorkout" -> {
                    dispatchPendingWorkout()
                    result.success(null)
                }
                "markWatchWorkoutEnded" -> {
                    PhoneWearListenerService.clearPendingTerminal(applicationContext, call.argument<String>("entityId"))
                    result.success(null)
                }
                "markWatchWorkoutApplied" -> {
                    // Dart has the watch's session in the database now, so the
                    // persisted copy has done its job.
                    PhoneWearListenerService.clearPendingWatchWorkout(applicationContext)
                    result.success(null)
                }
                "markWatchFastingCommandApplied" -> {
                    val commandId = call.argument<String>("command_id") ?: ""
                    PhoneWearListenerService.clearPendingFastingCommand(applicationContext, commandId)
                    sendFastingAckToWear(commandId)
                    result.success(null)
                }
                "markWatchQuickAddCommandApplied" -> {
                    val commandId = call.argument<String>("command_id") ?: ""
                    PhoneWearListenerService.clearPendingQuickAddCommand(applicationContext, commandId)
                    sendQuickAddAckToWear(commandId)
                    result.success(null)
                }
                "markWatchMacroCommandApplied" -> {
                    val commandId = call.argument<String>("command_id") ?: ""
                    PhoneWearListenerService.clearPendingMacroCommand(applicationContext, commandId)
                    sendMacroAckToWear(commandId)
                    result.success(null)
                }
                "markWatchRamblerCommandApplied" -> {
                    val commandId = call.argument<String>("command_id") ?: ""
                    PhoneWearListenerService.clearPendingRamblerCommand(applicationContext, commandId)
                    sendRamblerAckToWear(commandId)
                    result.success(null)
                }
                "syncMediaState" -> {
                    val mediaJson = call.argument<String>("media_json") ?: ""
                    syncMediaStateToWear(mediaJson)
                    result.success(null)
                }
                "getMediaInfoNative" -> {
                    result.success(getCurrentMediaInfoNative())
                }
                "mediaActionNative" -> {
                    val action = call.argument<String>("action") ?: ""
                    performMediaActionNative(action)
                    result.success(null)
                }
                "openMediaControlsPermission" -> {
                    startActivity(Intent("android.settings.ACTION_NOTIFICATION_LISTENER_SETTINGS"))
                    result.success(null)
                }
                "syncRestTimer" -> {
                    val restJson = call.argument<String>("rest_json") ?: ""
                    lifecycleScope.launch {
                        val delivered = runCatching {
                            wearSyncManager.sendRestTimer(restJson)
                        }.getOrDefault(false)
                        result.success(delivered)
                    }
                }
                "sendAchievement" -> {
                    val achievementJson = call.argument<String>("achievement_json") ?: ""
                    sendAchievementToWear(achievementJson)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        // Connect PhoneWearListenerService callbacks to Flutter MethodChannel
        PhoneWearListenerService.onWatchWorkoutStartListener = { sessionJson ->
            pendingSessionJson = sessionJson
            pendingJumpToWorkout = false
            runOnUiThread {
                dispatchPendingWorkout()
            }
        }

        PhoneWearListenerService.onWatchWorkoutUpdateListener = { sessionJson ->
            runOnUiThread {
                methodChannel?.invokeMethod("onWatchWorkoutUpdated", mapOf("session_json" to sessionJson))
            }
        }

        PhoneWearListenerService.onWatchWorkoutEndListener = { isDiscard, entityId ->
            runOnUiThread {
                methodChannel?.invokeMethod(
                    "onWatchWorkoutEnded",
                    mapOf("isDiscard" to isDiscard, "entityId" to entityId),
                )
            }
        }

        PhoneWearListenerService.onSyncRequestedListener = {
            runOnUiThread {
                methodChannel?.invokeMethod("onRequestSync", null)
            }
        }

        PhoneWearListenerService.onWatchFastingCommandListener = { commandJson ->
            runOnUiThread {
                methodChannel?.invokeMethod("onWatchFastingCommand", mapOf("command_json" to commandJson))
            }
        }

        PhoneWearListenerService.onWatchQuickAddCommandListener = { commandJson ->
            runOnUiThread {
                methodChannel?.invokeMethod("onWatchQuickAddCommand", mapOf("command_json" to commandJson))
            }
        }

        PhoneWearListenerService.onWatchMacroCommandListener = { commandJson ->
            runOnUiThread {
                methodChannel?.invokeMethod("onWatchMacroCommand", mapOf("command_json" to commandJson))
            }
        }

        PhoneWearListenerService.onWatchRamblerCommandListener = { commandJson ->
            runOnUiThread {
                methodChannel?.invokeMethod("onWatchRamblerCommand", mapOf("command_json" to commandJson))
            }
        }

        // ── Home-screen widget sync channel ──────────────────────────────────
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, widgetChannel)
            .setMethodCallHandler { call, result ->
                val prefs = CnsWidgetProvider.getPrefs(applicationContext)
                val editor = prefs.edit()

                // Stamp the day the payload belongs to (Dart derives it from
                // Clock). Providers compare it against today and fall back to
                // their placeholder rather than showing yesterday's numbers.
                call.argument<Number>("epochDay")?.let {
                    editor.putLong(KEY_SYNCED_EPOCH_DAY, it.toLong())
                }

                when (call.method) {
                    "syncNutrition", "syncMacros" -> {
                        call.argument<Int>("baseGoalKcal")?.let {
                            editor.putInt(TodayCaloriesSmallWidgetProvider.KEY_CALORIES_BASE_GOAL, it)
                        }
                        call.argument<Int>("foodKcal")?.let {
                            editor.putInt(TodayCaloriesSmallWidgetProvider.KEY_CALORIES_FOOD, it)
                        }
                        call.argument<Int>("exerciseKcal")?.let {
                            editor.putInt(TodayCaloriesSmallWidgetProvider.KEY_CALORIES_EXERCISE, it)
                        }
                        call.argument<Int>("remainingKcal")?.let {
                            editor.putInt(TodayCaloriesSmallWidgetProvider.KEY_CALORIES_REMAINING, it)
                        }
                        call.argument<Int>("carbsCurrent")?.let {
                            editor.putInt(CarbsWidgetProvider.KEY_CARBS_CURRENT, it)
                        }
                        call.argument<Int>("carbsTarget")?.let {
                            editor.putInt(CarbsWidgetProvider.KEY_CARBS_TARGET, it)
                        }
                        call.argument<Int>("fatCurrent")?.let {
                            editor.putInt(FatWidgetProvider.KEY_FAT_CURRENT, it)
                        }
                        call.argument<Int>("fatTarget")?.let {
                            editor.putInt(FatWidgetProvider.KEY_FAT_TARGET, it)
                        }
                        call.argument<Int>("proteinCurrent")?.let {
                            editor.putInt(ProteinWidgetProvider.KEY_PROTEIN_CURRENT, it)
                        }
                        call.argument<Int>("proteinTarget")?.let {
                            editor.putInt(ProteinWidgetProvider.KEY_PROTEIN_TARGET, it)
                        }
                        editor.apply()
                        refreshWidgets(
                            TodayCaloriesSmallWidgetProvider::class.java,
                            TodayCaloriesMediumWidgetProvider::class.java,
                            TodayMacrosMediumWidgetProvider::class.java,
                            CarbsWidgetProvider::class.java,
                            FatWidgetProvider::class.java,
                            ProteinWidgetProvider::class.java,
                        )
                        result.success(null)
                    }

                    "syncCns" -> {
                        val readinessPct = call.argument<Int>("readinessPct") ?: 0
                        val status = call.argument<String>("status") ?: "—"
                        editor.putInt(
                            CnsWidgetProvider.KEY_CNS_READINESS,
                            readinessPct
                        )
                        editor.putString(
                            CnsWidgetProvider.KEY_CNS_STATUS,
                            status
                        )
                        editor.apply()
                        refreshWidgets(CnsWidgetProvider::class.java)
                        syncCnsToWear(readinessPct, status)
                        result.success(null)
                    }

                    "syncRecovery" -> {
                        editor.putInt(
                            RecoveryWidgetProvider.KEY_RECOVERY_SCORE,
                            call.argument<Int>("scorePct") ?: -1
                        )
                        val muscles = JSONArray()
                        call.argument<List<Map<String, Any>>>("muscles")?.forEach {
                            muscles.put(JSONObject().put("name", it["name"]).put("score", it["score"]))
                        }
                        editor.putString(RecoveryWidgetProvider.KEY_RECOVERY_MUSCLES, muscles.toString())
                        editor.apply()
                        refreshWidgets(RecoveryWidgetProvider::class.java)
                        result.success(null)
                    }

                    "syncFasting" -> {
                        val startedAt = call.argument<Number>("startedAtMs")?.toLong()
                        val target = call.argument<Number>("targetSeconds")?.toLong()
                        val plan = call.argument<String>("planLabel")
                        if (startedAt != null) {
                            editor.putLong(FastingWidgetProvider.KEY_FASTING_STARTED_AT, startedAt)
                        } else {
                            editor.remove(FastingWidgetProvider.KEY_FASTING_STARTED_AT)
                        }
                        if (target != null) {
                            editor.putLong(FastingWidgetProvider.KEY_FASTING_TARGET_SECONDS, target)
                        } else {
                            editor.remove(FastingWidgetProvider.KEY_FASTING_TARGET_SECONDS)
                        }
                        if (plan != null) {
                            editor.putString(FastingWidgetProvider.KEY_FASTING_PLAN, plan)
                        } else {
                            editor.remove(FastingWidgetProvider.KEY_FASTING_PLAN)
                        }
                        editor.apply()
                        refreshWidgets(FastingWidgetProvider::class.java)
                        result.success(null)
                    }

                    "syncWidgetData" -> {
                        val key = call.argument<String>("key")
                        val providers = key?.let { HxWidgetProvider.DATA_PROVIDERS[it] }
                        if (providers == null) {
                            result.error("UNKNOWN_KEY", "No widget for key $key", null)
                            return@setMethodCallHandler
                        }
                        val data = call.argument<Map<String, Any?>>("data")
                        if (data == null) {
                            editor.remove(HxWidgetProvider.KEY_DATA_PREFIX + key)
                        } else {
                            editor.putString(HxWidgetProvider.KEY_DATA_PREFIX + key, JSONObject(data).toString())
                        }
                        editor.apply()
                        refreshWidgets(*providers)
                        result.success(null)
                    }

                    "syncTheme" -> {
                        editor.putString(
                            HxWidgetPalette.KEY_THEME_MODE,
                            call.argument<String>("mode") ?: "system"
                        )
                        call.argument<Map<String, Number>>("dark")?.let {
                            editor.putString(HxWidgetPalette.KEY_THEME_DARK, JSONObject(it).toString())
                        }
                        call.argument<Map<String, Number>>("light")?.let {
                            editor.putString(HxWidgetPalette.KEY_THEME_LIGHT, JSONObject(it).toString())
                        }
                        call.argument<Int>("transparency")?.let {
                            editor.putInt(HxWidgetPalette.KEY_TRANSPARENCY, it)
                        }
                        call.argument<String>("shape")?.let {
                            editor.putString(HxWidgetPalette.KEY_SHAPE, it)
                        }
                        editor.apply()
                        refreshWidgets(*HxWidgetProvider.ALL_PROVIDERS)
                        result.success(null)
                    }

                    "clearAll" -> {
                        editor.clear()
                        editor.apply()
                        refreshWidgets(*HxWidgetProvider.ALL_PROVIDERS)
                        syncCnsToWear(0, "—")
                        result.success(null)
                    }

                    "takePendingAction" -> {
                        // Dart's first call after registering its handler. Anything a
                        // widget tap queued before that point (cold start) is handed
                        // over here, since invokeMethod to a not-yet-registered
                        // handler is silently dropped.
                        dartWidgetReady = true
                        val pending = pendingWidgetAction
                        pendingWidgetAction = null
                        result.success(
                            pending?.let { mapOf("method" to it.first, "args" to it.second) }
                        )
                    }

                    else -> result.notImplemented()
                }
            }

        // ── Workout Bubble (floating chat head) channel ───────────────────────
        val bubble = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, bubbleChannel)
        bubbleMethodChannel = bubble
        bubble.setMethodCallHandler { call, result ->
            when (call.method) {
                "show" -> {
                    // Drift row ids arrive as Int or Long depending on
                    // magnitude, so read them as a plain Number.
                    val sessionId = call.argument<Number>("sessionId")?.toLong()
                    val startedAt = call.argument<Number>("startedAtEpochMs")?.toLong()
                    if (sessionId == null || startedAt == null) {
                        result.error(
                            "bad_args",
                            "sessionId and startedAtEpochMs are required",
                            null,
                        )
                    } else {
                        WorkoutBubbleController.show(
                            applicationContext,
                            WorkoutBubbleController.BubbleSnapshot(
                                sessionId = sessionId,
                                startedAtEpochMs = startedAt,
                                exerciseName = call.argument<String>("exerciseName").orEmpty(),
                                subtitle = call.argument<String>("subtitle").orEmpty(),
                                setNumber = call.argument<String>("setNumber") ?: "1",
                                weight = call.argument<String>("weight") ?: "-",
                                reps = call.argument<String>("reps") ?: "-",
                                rpe = call.argument<String>("rpe") ?: "RPE",
                                totalSetsText = call.argument<String>("totalSetsText") ?: "0",
                                tonnageText = call.argument<String>("tonnageText") ?: "0 kg",
                                lastSetText = call.argument<String>("lastSetText"),
                                targetSetId = call.argument<Number>("targetSetId")?.toLong(),
                                isWarmup = call.argument<Boolean>("isWarmup") ?: false,
                                actions = parseBubbleActions(call.argument("actions")),
                            ),
                        )
                        result.success(null)
                    }
                }

                "hide" -> {
                    WorkoutBubbleController.hide(applicationContext)
                    result.success(null)
                }

                "canDrawOverlays" -> {
                    result.success(WorkoutBubbleController.canDrawOverlays(applicationContext))
                }

                else -> result.notImplemented()
            }
        }

        // Control taps in the bubble's popup are applied by Dart through the
        // same command helper the notification actions use — this side only
        // forwards the shared action ID.
        WorkoutBubbleController.onAction = { actionId, sessionId, setId, value ->
            runOnUiThread {
                bubbleMethodChannel?.invokeMethod(
                    "onBubbleAction",
                    mapOf(
                        "actionId" to actionId,
                        "sessionId" to sessionId,
                        "setId" to setId,
                        "value" to value,
                    ),
                )
            }
        }
    }

    private fun parseBubbleActions(raw: List<Map<String, Any?>>?): List<WorkoutBubbleController.BubbleAction> {
        if (raw == null) return emptyList()
        return raw.mapNotNull { entry ->
            val id = entry["id"] as? String ?: return@mapNotNull null
            WorkoutBubbleController.BubbleAction(
                id = id,
                label = entry["label"] as? String ?: id,
                primary = entry["primary"] as? Boolean ?: false,
            )
        }
    }

    private var dartWidgetReady = false
    private var pendingWidgetAction: Pair<String, Map<String, Any?>?>? = null
    private var pendingSessionJson: String? = null
    private var pendingJumpToWorkout: Boolean = false

    /**
     * Thin wrapper over the shared [broadcastWidgetUpdate] helper in
     * WidgetFreshness.kt, kept so the vararg call sites above read unchanged.
     * WidgetBootReceiver calls the shared helper directly.
     */
    private fun refreshWidgets(vararg providerClasses: Class<*>) {
        broadcastWidgetUpdate(applicationContext, providerClasses.toList())
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleWorkoutsIntent(intent)
    }

    override fun onStart() {
        super.onStart()
        // While any part of the app is on screen the bubble is refused outright
        // (see WorkoutBubbleController.show), so a show() that was already in
        // flight from Dart when the app came back cannot land on top of it.
        WorkoutBubbleController.appInForeground = true
        WorkoutBubbleController.hide(applicationContext)
    }

    override fun onStop() {
        // Cleared before super, so it is already false when Flutter reports the
        // app as hidden and Dart asks for the bubble.
        WorkoutBubbleController.appInForeground = false
        super.onStop()
    }

    override fun onResume() {
        super.onResume()
        // Native guard: the bubble must never float on top of the app itself.
        // Dart hides it from its own lifecycle listener too, but that only
        // works once the engine is running — this covers a cold start opened
        // straight from the bubble.
        WorkoutBubbleController.clearDismissed()
        WorkoutBubbleController.hide(applicationContext)
        handleWorkoutsIntent(intent)
    }

    override fun onDestroy() {
        // The overlay deliberately outlives this Activity, but the Flutter
        // engine does not. Leaving the sink attached would have popup taps
        // invoke a dead channel and silently do nothing; nulling it makes the
        // controller fall back to reopening the app instead.
        WorkoutBubbleController.onAction = null
        bubbleMethodChannel = null
        super.onDestroy()
    }

    private fun handleWorkoutsIntent(intent: Intent?) {
        if (intent?.action == ScannerWidgetProvider.ACTION_SCAN) {
            dispatchWidgetAction("openScanner")
            intent?.action = null
        }

        if (intent?.action == TodayCaloriesMediumWidgetProvider.ACTION_SEARCH_FOOD) {
            dispatchWidgetAction("openFoodSearch")
            intent?.action = null
        }

        if (intent?.action == HxWidgetProvider.ACTION_WIDGET_COMMAND) {
            dispatchWidgetAction(
                "widgetCommand",
                mapOf(
                    "command" to intent.getStringExtra(HxWidgetProvider.EXTRA_COMMAND),
                    "arg" to intent.getStringExtra(HxWidgetProvider.EXTRA_ARG),
                ),
            )
            intent.action = null
        }

        if (intent?.action == HxWidgetProvider.ACTION_OPEN_ROUTE) {
            dispatchWidgetAction(
                "openRoute",
                mapOf("route" to intent.getStringExtra(HxWidgetProvider.EXTRA_ROUTE)),
            )
            intent.action = null
        }

        if (intent?.action == TodayCaloriesSmallWidgetProvider.ACTION_OPEN_NUTRITION) {
            dispatchWidgetAction("openNutrition")
            intent?.action = null
        }

        if (intent?.getBooleanExtra("open_active_workout", false) == true) {
            val sessionJson = intent.getStringExtra("session_json")
            val action = intent.getStringExtra("workout_action")
            pendingJumpToWorkout = true
            intent.removeExtra("open_active_workout")
            intent.removeExtra("workout_action")
            if (sessionJson != null) {
                pendingSessionJson = sessionJson
                dispatchPendingWorkout()
            } else {
                openActiveWorkoutInFlutter(action)
            }
        }
    }

    private fun openActiveWorkoutInFlutter(action: String? = null) {
        dispatchWidgetAction("openActiveWorkout", if (action != null) mapOf("action" to action) else null)
    }

    /**
     * Delivers a widget tap to Dart, or parks it until Dart asks for it
     * ("takePendingAction"). Only the latest tap is kept.
     */
    private fun dispatchWidgetAction(method: String, args: Map<String, Any?>? = null) {
        val messenger = flutterEngine?.dartExecutor?.binaryMessenger
        if (dartWidgetReady && messenger != null) {
            MethodChannel(messenger, widgetChannel).invokeMethod(method, args)
        } else {
            pendingWidgetAction = method to args
        }
    }

    /**
     * Hands the watch's session to Dart.
     *
     * The persisted copy is deliberately NOT cleared here. `invokeMethod` is
     * fire-and-forget, and both callers run before Dart has registered its
     * watch handlers: `onResume` (notification tap) fires before the first
     * widget build, and `checkPendingWatchWorkout` is invoked from `main()`.
     * Clearing on dispatch therefore threw the workout away in exactly the
     * case it mattered — opening the app from the "started on watch"
     * notification. Dart acks via `markWatchWorkoutApplied` once the session
     * is in the database; until then the copy survives to be replayed.
     */
    private fun dispatchPendingWorkout() {
        val sessionJson = pendingSessionJson
        if (sessionJson != null) {
            val jump = pendingJumpToWorkout
            pendingSessionJson = null
            pendingJumpToWorkout = false
            methodChannel?.invokeMethod(
                "onWatchWorkoutStarted",
                mapOf("session_json" to sessionJson, "jump_to_workout" to jump)
            )
        } else {
            val storedSessionJson = PhoneWearListenerService.pendingWatchWorkout(applicationContext)
            if (storedSessionJson != null) {
                methodChannel?.invokeMethod(
                    "onWatchWorkoutUpdated",
                    mapOf("session_json" to storedSessionJson)
                )
            }
        }

        PhoneWearListenerService.pendingTerminal(applicationContext)?.let { raw ->
            runCatching {
                val terminal = JSONObject(raw)
                val snapshot = terminal.optString("session_json")
                if (snapshot.isNotBlank()) methodChannel?.invokeMethod(
                    "onWatchWorkoutUpdated", mapOf("session_json" to snapshot))
                methodChannel?.invokeMethod("onWatchWorkoutEnded", mapOf(
                    "entityId" to terminal.optString("entityId"),
                    "isDiscard" to terminal.optBoolean("isDiscard")))
            }
        }

        for (commandJson in PhoneWearListenerService.pendingFastingCommands(applicationContext)) {
            methodChannel?.invokeMethod(
                "onWatchFastingCommand",
                mapOf("command_json" to commandJson),
            )
        }
        for (commandJson in PhoneWearListenerService.pendingQuickAddCommands(applicationContext)) {
            methodChannel?.invokeMethod(
                "onWatchQuickAddCommand",
                mapOf("command_json" to commandJson),
            )
        }
        for (commandJson in PhoneWearListenerService.pendingMacroCommands(applicationContext)) {
            methodChannel?.invokeMethod(
                "onWatchMacroCommand",
                mapOf("command_json" to commandJson),
            )
        }
        for (commandJson in PhoneWearListenerService.pendingRamblerCommands(applicationContext)) {
            methodChannel?.invokeMethod(
                "onWatchRamblerCommand",
                mapOf("command_json" to commandJson),
            )
        }
    }

    // ── Wearable DataClient Sync Helpers ─────────────────────────────────────

    private fun syncMacrosToWear(
        calories: Int,
        protein: Int,
        carbs: Int,
        fats: Int,
        fasting: String,
        weeklyTonnage: Double,
        weeklySets: Int,
        weeklyVolumeJson: String,
        nutrientTrendsJson: String = "[]",
        calorieGoal: Int = 2000,
        proteinGoal: Int = 150,
        carbsGoal: Int = 200,
        fatGoal: Int = 65,
        waterGoal: Int = 2000,
        waterMl: Int = 0,
        day: String? = null,
    ) {
        val putDataMapReq = PutDataMapRequest.create("/herculex_sync_data")
        putDataMapReq.dataMap.putInt("calories", calories)
        putDataMapReq.dataMap.putInt("protein", protein)
        putDataMapReq.dataMap.putInt("carbs", carbs)
        putDataMapReq.dataMap.putInt("fats", fats)
        putDataMapReq.dataMap.putString("fasting", fasting)
        putDataMapReq.dataMap.putDouble("weekly_tonnage", weeklyTonnage)
        putDataMapReq.dataMap.putInt("weekly_sets", weeklySets)
        putDataMapReq.dataMap.putString("weekly_volume_json", weeklyVolumeJson)
        putDataMapReq.dataMap.putString("nutrient_trends_json", nutrientTrendsJson)
        putDataMapReq.dataMap.putInt("calorie_goal", calorieGoal)
        putDataMapReq.dataMap.putInt("protein_goal", proteinGoal)
        putDataMapReq.dataMap.putInt("carbs_goal", carbsGoal)
        putDataMapReq.dataMap.putInt("fat_goal", fatGoal)
        putDataMapReq.dataMap.putInt("water_goal", waterGoal)
        putDataMapReq.dataMap.putInt("water_ml", waterMl)
        if (!day.isNullOrBlank()) {
            putDataMapReq.dataMap.putString("day", day)
        }
        putDataMapReq.dataMap.putLong("timestamp", System.currentTimeMillis())
        val putDataReq = putDataMapReq.asPutDataRequest().setUrgent()
        Wearable.getDataClient(this).putDataItem(putDataReq)
            .addOnSuccessListener { Log.d("WearSync", "Synced macros & volume to wear") }
            .addOnFailureListener { e -> Log.e("WearSync", "Failed to sync macros & volume", e) }
    }

    private fun syncCnsToWear(readinessPct: Int, status: String) {
        val putDataMapReq = PutDataMapRequest.create("/herculex_cns_data")
        putDataMapReq.dataMap.putInt("readiness_pct", readinessPct)
        putDataMapReq.dataMap.putString("status", status)
        putDataMapReq.dataMap.putLong("timestamp", System.currentTimeMillis())
        val putDataReq = putDataMapReq.asPutDataRequest().setUrgent()
        Wearable.getDataClient(this).putDataItem(putDataReq)
            .addOnSuccessListener { Log.d("WearSync", "Synced CNS to wear: $readinessPct% $status") }
            .addOnFailureListener { e -> Log.e("WearSync", "Failed to sync CNS to wear", e) }
    }

    private fun syncFastingSnapshotToWear(fastingJson: String) {
        lifecycleScope.launch {
            try {
                wearSyncManager.syncFastingSnapshot(fastingJson)
                Log.d("WearSync", "Synced fasting snapshot to wear")
            } catch (e: Exception) {
                Log.e("WearSync", "Failed to sync fasting snapshot", e)
            }
        }
    }

    private fun syncWorkoutsToWear(workoutsJson: String) {
        val putDataMapReq = PutDataMapRequest.create("/herculex_workout_data")
        putDataMapReq.dataMap.putString("workouts_json", workoutsJson)
        putDataMapReq.dataMap.putLong("timestamp", System.currentTimeMillis())
        val putDataReq = putDataMapReq.asPutDataRequest().setUrgent()
        Wearable.getDataClient(this).putDataItem(putDataReq)
            .addOnSuccessListener { Log.d("WearSync", "Synced workouts to wear") }
            .addOnFailureListener { e -> Log.e("WearSync", "Failed to sync workouts", e) }
    }

    private fun syncCatalogToWear(catalogJson: String) {
        val putDataMapReq = PutDataMapRequest.create("/herculex_catalog_data")
        putDataMapReq.dataMap.putString("catalog_json", catalogJson)
        putDataMapReq.dataMap.putLong("timestamp", System.currentTimeMillis())
        val putDataReq = putDataMapReq.asPutDataRequest().setUrgent()
        Wearable.getDataClient(this).putDataItem(putDataReq)
            .addOnSuccessListener { Log.d("WearSync", "Synced catalog to wear") }
            .addOnFailureListener { e -> Log.e("WearSync", "Failed to sync catalog", e) }
    }

    private fun syncQuickAddFoodsToWear(quickAddJson: String) {
        val putDataMapReq = PutDataMapRequest.create("/herculex_quickadd_data")
        putDataMapReq.dataMap.putString("quickadd_json", quickAddJson)
        putDataMapReq.dataMap.putLong("timestamp", System.currentTimeMillis())
        val putDataReq = putDataMapReq.asPutDataRequest().setUrgent()
        Wearable.getDataClient(this).putDataItem(putDataReq)
            .addOnSuccessListener { Log.d("WearSync", "Synced quick-add foods to wear") }
            .addOnFailureListener { e -> Log.e("WearSync", "Failed to sync quick-add foods", e) }
    }

    private fun syncActiveSessionToWear(sessionJson: String, isStart: Boolean) {
        // Fast path: MessageClient delivery to a connected watch is near-instant,
        // unlike DataClient puts which the system can batch/coalesce.
        // wearSyncManager also persists the state for reconnect replay.
        lifecycleScope.launch {
            try {
                wearSyncManager.syncActiveSession(sessionJson, isStart)
                Log.d("WearSync", "Synced active session to wear (isStart=$isStart)")
            } catch (e: Exception) {
                Log.e("WearSync", "Failed to sync active session to wear", e)
            }
        }
    }

    private fun syncMediaStateToWear(mediaJson: String) {
        lifecycleScope.launch {
            try {
                wearSyncManager.syncMediaState(mediaJson)
                Log.d("WearSync", "Synced media state to wear: $mediaJson")
            } catch (e: Exception) {
                Log.e("WearSync", "Failed to sync media state to wear", e)
            }
        }
    }

    /// Replaces the `flutter_media_controller` plugin's own `getMediaInfo` —
    /// that plugin's native side calls `getActiveSessions()` scoped to
    /// `MediaControlWidgetProvider` (a plain `AppWidgetProvider`, never
    /// granted or grantable notification-listener access), so it always
    /// throws `SecurityException` and silently falls back to "no track
    /// playing". The listener actually declared and grantable in our
    /// manifest is the plugin's `MediaNotificationListener` service — this
    /// queries against that instead. Also prefers a session that's actually
    /// [PlaybackState.STATE_PLAYING] over `getActiveSessions()`'s first
    /// entry, which has no ordering guarantee and can be some other app's
    /// paused/idle session ahead of Spotify's.
    private fun getCurrentMediaInfoNative(): Map<String, Any> {
        val audioManager = getSystemService(android.content.Context.AUDIO_SERVICE) as? android.media.AudioManager
        val stream = android.media.AudioManager.STREAM_MUSIC
        val curVol = audioManager?.getStreamVolume(stream) ?: 8
        val maxVol = audioManager?.getStreamMaxVolume(stream) ?: 15
        val volPercent = if (maxVol > 0) curVol * 100 / maxVol else 50

        val mediaSessionManager = getSystemService(android.content.Context.MEDIA_SESSION_SERVICE)
            as android.media.session.MediaSessionManager
        val componentName = ComponentName(
            this,
            com.example.flutter_media_controller.MediaNotificationListener::class.java,
        )
        try {
            val controllers = mediaSessionManager.getActiveSessions(componentName)
            val spotifyPlaying = controllers.firstOrNull {
                it.packageName.contains("spotify", ignoreCase = true) && it.playbackState.isAudiblyPlaying()
            }
            val anyPlaying = controllers.firstOrNull { it.playbackState.isAudiblyPlaying() }
            val spotifyAny = controllers.firstOrNull { it.packageName.contains("spotify", ignoreCase = true) }
            val controller = spotifyPlaying ?: anyPlaying ?: spotifyAny ?: controllers.firstOrNull()

            if (controller != null) {
                val metadata = controller.metadata
                val isPlaying = controller.playbackState.isAudiblyPlaying()
                val artwork = metadata?.getBitmap(android.media.MediaMetadata.METADATA_KEY_ART)
                    ?: metadata?.getBitmap(android.media.MediaMetadata.METADATA_KEY_ALBUM_ART)
                val thumbnailBase64 = artwork?.let { bitmap ->
                    val out = java.io.ByteArrayOutputStream()
                    // Wear Data Layer messages have a practical payload ceiling;
                    // 160px JPEG keeps cover art comfortably below it.
                    val size = minOf(bitmap.width, bitmap.height, 160)
                    val scaled = if (bitmap.width > size || bitmap.height > size) {
                        android.graphics.Bitmap.createScaledBitmap(bitmap, size, size, true)
                    } else bitmap
                    scaled.compress(android.graphics.Bitmap.CompressFormat.JPEG, 70, out)
                    android.util.Base64.encodeToString(out.toByteArray(), android.util.Base64.DEFAULT)
                } ?: ""
                return mapOf(
                    "track" to (metadata?.getString(android.media.MediaMetadata.METADATA_KEY_TITLE) ?: ""),
                    "artist" to (metadata?.getString(android.media.MediaMetadata.METADATA_KEY_ARTIST) ?: ""),
                    "isPlaying" to isPlaying,
                    "packageName" to controller.packageName,
                    "thumbnailUrl" to thumbnailBase64,
                    "positionMs" to (controller.playbackState?.position ?: 0L),
                    "durationMs" to (metadata?.getLong(android.media.MediaMetadata.METADATA_KEY_DURATION) ?: 0L),
                    "volume" to curVol,
                    "maxVolume" to maxVol,
                    "volumePercent" to volPercent,
                    "hasPermission" to true,
                )
            }
        } catch (e: SecurityException) {
            Log.w("MediaInfo", "Notification listener access not granted for MediaNotificationListener", e)
            return mapOf(
                "track" to "", "artist" to "", "isPlaying" to false, "packageName" to "",
                "thumbnailUrl" to "", "volume" to curVol, "maxVolume" to maxVol,
                "volumePercent" to volPercent, "hasPermission" to false
            )
        }
        return mapOf(
            "track" to "", "artist" to "", "isPlaying" to false, "packageName" to "",
            "thumbnailUrl" to "", "volume" to curVol, "maxVolume" to maxVol,
            "volumePercent" to volPercent, "hasPermission" to true
        )
    }

    /// Replaces the `flutter_media_controller` plugin's own `mediaAction` —
    /// same wrong-`ComponentName` bug as [getCurrentMediaInfoNative], so
    /// watch/phone transport commands (play/pause/next/previous) silently
    /// no-op via the plugin's native path.
    private fun performMediaActionNative(action: String) {
        val mediaSessionManager = getSystemService(android.content.Context.MEDIA_SESSION_SERVICE)
            as android.media.session.MediaSessionManager
        val componentName = ComponentName(
            this,
            com.example.flutter_media_controller.MediaNotificationListener::class.java,
        )
        try {
            val controllers = mediaSessionManager.getActiveSessions(componentName)
            val spotifyPlaying = controllers.firstOrNull {
                it.packageName.contains("spotify", ignoreCase = true) && it.playbackState.isAudiblyPlaying()
            }
            val anyPlaying = controllers.firstOrNull { it.playbackState.isAudiblyPlaying() }
            val spotifyAny = controllers.firstOrNull { it.packageName.contains("spotify", ignoreCase = true) }
            val controller = spotifyPlaying ?: anyPlaying ?: spotifyAny ?: controllers.firstOrNull() ?: return
            when (action) {
                "previous" -> controller.transportControls.skipToPrevious()
                "next" -> controller.transportControls.skipToNext()
                "play" -> controller.transportControls.play()
                "pause" -> controller.transportControls.pause()
                "playPause", "play_pause" -> {
                    if (controller.playbackState.isAudiblyPlaying()) {
                        controller.transportControls.pause()
                    } else {
                        controller.transportControls.play()
                    }
                }
            }
        } catch (e: SecurityException) {
            Log.w("MediaInfo", "Notification listener access not granted for MediaNotificationListener", e)
        }
    }

    private fun android.media.session.PlaybackState?.isAudiblyPlaying(): Boolean =
        this?.state == android.media.session.PlaybackState.STATE_PLAYING ||
            this?.state == android.media.session.PlaybackState.STATE_BUFFERING ||
            this?.state == android.media.session.PlaybackState.STATE_CONNECTING

    private fun sendAchievementToWear(achievementJson: String) {
        if (achievementJson.isBlank()) return
        lifecycleScope.launch {
            try {
                wearSyncManager.sendAchievement(achievementJson)
                Log.d("WearSync", "Sent achievement to wear: $achievementJson")
            } catch (e: Exception) {
                Log.e("WearSync", "Failed to send achievement to wear", e)
            }
        }
    }

    private fun endWorkoutOnWear(entityId: String, outcome: String) {
        PhoneWearListenerService.clearPendingWatchWorkout(applicationContext)
        PhoneWearListenerService.clearNotifiedWatchSession(applicationContext)
        lifecycleScope.launch {
            try {
                wearSyncManager.endActiveSession(entityId, outcome)
                Log.d("WearSync", "Synced session end to wear")
            } catch (e: Exception) {
                Log.e("WearSync", "Failed to sync session end to wear", e)
            }
        }
    }

    private fun sendFastingAckToWear(commandId: String) {
        if (commandId.isBlank()) return
        lifecycleScope.launch {
            try {
                wearSyncManager.sendRealtimeEvent(
                    com.ams.herculex.sync.WearSyncPaths.MESSAGE_FASTING_ACK,
                    "{\"commandId\":\"$commandId\"}",
                )
            } catch (e: Exception) {
                Log.e("WearSync", "Failed to ack fasting command", e)
            }
        }
    }

    private fun sendQuickAddAckToWear(commandId: String) {
        if (commandId.isBlank()) return
        lifecycleScope.launch {
            try {
                wearSyncManager.sendRealtimeEvent(
                    com.ams.herculex.sync.WearSyncPaths.MESSAGE_QUICKADD_ACK,
                    "{\"commandId\":\"$commandId\"}",
                )
            } catch (e: Exception) {
                Log.e("WearSync", "Failed to ack quick-add command", e)
            }
        }
    }

    private fun sendMacroAckToWear(commandId: String) {
        if (commandId.isBlank()) return
        lifecycleScope.launch {
            try {
                wearSyncManager.sendRealtimeEvent(
                    com.ams.herculex.sync.WearSyncPaths.MESSAGE_MACRO_ACK,
                    "{\"commandId\":\"$commandId\"}",
                )
            } catch (e: Exception) {
                Log.e("WearSync", "Failed to ack macro command", e)
            }
        }
    }

    private fun sendRamblerAckToWear(commandId: String) {
        if (commandId.isBlank()) return
        lifecycleScope.launch {
            try {
                wearSyncManager.sendRealtimeEvent(
                    com.ams.herculex.sync.WearSyncPaths.MESSAGE_RAMBLER_ACK,
                    "{\"commandId\":\"$commandId\"}",
                )
            } catch (e: Exception) {
                Log.e("WearSync", "Failed to ack rambler command", e)
            }
        }
    }
}
