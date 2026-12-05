package dev.openbot.flutter_native_widgets

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import io.flutter.embedding.engine.plugins.FlutterPlugin

/** FlutterNativeWidgetsPlugin */
class FlutterNativeWidgetsPlugin :
    FlutterPlugin,
    CounterHostApi {

    private var context: Context? = null

    override fun onAttachedToEngine(flutterPluginBinding: FlutterPlugin.FlutterPluginBinding) {
        context = flutterPluginBinding.applicationContext
        CounterHostApi.setUp(flutterPluginBinding.binaryMessenger, this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        CounterHostApi.setUp(binding.binaryMessenger, null)
        context = null
    }

    private fun prefs(ctx: Context) =
        ctx.getSharedPreferences(PREFS_FILE, Context.MODE_PRIVATE)

    override suspend fun update(id: String, value: Long) {
        val ctx = context ?: throw FlutterError(
            "no_context",
            "El plugin no está adjunto a un contexto de aplicación.",
            null,
        )
        val current = prefs(ctx)
        val editor = current.edit().putLong(id, value)
        // Keep the snapshot coherent when a 0.1.0-style update lands after a
        // combined state exists.
        current.getString(snapshotKey(id), null)?.let { existing ->
            val snapshot = try { org.json.JSONObject(existing) } catch (e: Exception) { null }
            if (snapshot != null) {
                snapshot.put("value", value)
                editor.putString(snapshotKey(id), snapshot.toString())
            }
        }
        val committed = editor.commit()
        if (!committed) {
            throw FlutterError(
                "write_failed",
                "No se pudo persistir el valor $value para $id en SharedPreferences.",
                id,
            )
        }
        reloadWidgets(ctx, id, value)
    }

    override suspend fun updateState(id: String, value: Long?, status: String?) {
        if (value == null && status == null) {
            throw FlutterError(
                "empty_update",
                "updateState requiere al menos value o status no nulo.",
                id,
            )
        }
        val ctx = context ?: throw FlutterError(
            "no_context",
            "El plugin no está adjunto a un contexto de aplicación.",
            null,
        )
        // Read-modify-write in one atomic commit. The widget reads the snapshot
        // first, so it never mixes value and status from different updates even
        // if a write lands between its two reads. Legacy keys stay for 0.1.0
        // readers and the read/readStatus channel methods.
        val current = prefs(ctx)
        val editor = current.edit()
        if (value != null) editor.putLong(id, value)
        if (status != null) editor.putString(statusKey(id), status)
        val snapValue = value
            ?: if (current.contains(id)) current.getLong(id, 0) else null
        val snapStatus = status ?: current.getString(statusKey(id), null)
        // One single snapshot key: the widget reads both fields from one atomic
        // value, so it can never mix generations even if a write lands between
        // two reads.
        val snapshot = org.json.JSONObject()
        if (snapValue != null) snapshot.put("value", snapValue)
        if (snapStatus != null) snapshot.put("status", snapStatus)
        if (snapshot.length() > 0) editor.putString(snapshotKey(id), snapshot.toString())
        // One atomic commit: the widget never reads a value/status mix from
        // different versions.
        val committed = editor.commit()
        if (!committed) {
            throw FlutterError(
                "write_failed",
                "No se pudo persistir el estado para $id en SharedPreferences.",
                id,
            )
        }
        reloadWidgetState(ctx, id, value, status)
    }

    override fun readStatus(id: String): String? {
        val ctx = context ?: return null
        return prefs(ctx).getString(statusKey(id), null)
    }

    override fun read(id: String): Long? {
        val ctx = context ?: return null
        val prefs = prefs(ctx)
        return if (prefs.contains(id)) prefs.getLong(id, 0) else null
    }

    private fun reloadWidgetState(ctx: Context, key: String, value: Long?, status: String?) {
        val receiverName = glanceReceiverClassName(ctx) ?: return
        val receiverClass = try {
            Class.forName(receiverName)
        } catch (e: ClassNotFoundException) {
            throw FlutterError(
                "receiver_missing",
                "El receiver declarado en dev.openbot.flutter_native_widgets.GLANCE_RECEIVER no existe: $receiverName",
                receiverName,
            )
        }
        try {
            val apply = receiverClass.getMethod(
                "applyStateUpdate",
                Context::class.java,
                String::class.java,
                java.lang.Long::class.javaObjectType,
                String::class.java,
                String::class.java,
            )
            apply.invoke(null, ctx, key, value, if (status != null) statusKey(key) else null, status)
            return
        } catch (e: NoSuchMethodException) {
            // This receiver predates applyStateUpdate.
        }
        if (value != null) {
            reloadWidgets(ctx, key, value)
        } else {
            broadcastReload(ctx, receiverClass)
        }
    }

    private fun broadcastReload(ctx: Context, receiverClass: Class<*>) {
        val component = ComponentName(ctx, receiverClass)
        val ids = AppWidgetManager.getInstance(ctx).getAppWidgetIds(component)
        if (ids.isNotEmpty()) {
            ctx.sendBroadcast(
                Intent(AppWidgetManager.ACTION_APPWIDGET_UPDATE)
                    .setComponent(component)
                    .putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids)
            )
        }
    }

    private fun reloadWidgets(ctx: Context, key: String, value: Long) {
        val receiverName = glanceReceiverClassName(ctx) ?: return
        val receiverClass = try {
            Class.forName(receiverName)
        } catch (e: ClassNotFoundException) {
            throw FlutterError(
                "receiver_missing",
                "El receiver declarado en dev.openbot.flutter_native_widgets.GLANCE_RECEIVER no existe: $receiverName",
                receiverName,
            )
        }
        // Generated receivers expose a static applyUpdate method that serializes
        // Glance writes per instance. Fall back to a broadcast for older receivers.
        try {
            val apply = receiverClass.getMethod(
                "applyUpdate",
                Context::class.java,
                String::class.java,
                java.lang.Long.TYPE,
            )
            apply.invoke(null, ctx, key, value)
            return
        } catch (e: NoSuchMethodException) {
            // This receiver predates applyUpdate.
        }
        val component = ComponentName(ctx, receiverClass)
        val ids = AppWidgetManager.getInstance(ctx).getAppWidgetIds(component)
        if (ids.isNotEmpty()) {
            ctx.sendBroadcast(
                Intent(AppWidgetManager.ACTION_APPWIDGET_UPDATE)
                    .setComponent(component)
                    .putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids)
            )
        }
    }

    private fun glanceReceiverClassName(ctx: Context): String? {
        val info = if (android.os.Build.VERSION.SDK_INT >= 33) {
            ctx.packageManager.getApplicationInfo(
                ctx.packageName,
                PackageManager.ApplicationInfoFlags.of(PackageManager.GET_META_DATA.toLong()),
            )
        } else {
            @Suppress("DEPRECATION")
            ctx.packageManager.getApplicationInfo(ctx.packageName, PackageManager.GET_META_DATA)
        }
        val declared = info.metaData?.getString(GLANCE_RECEIVER_METADATA) ?: return null
        return if (declared.startsWith(".")) ctx.packageName + declared else declared
    }

    companion object {
        const val PREFS_FILE = "flutter_native_widgets"
        const val GLANCE_RECEIVER_METADATA = "dev.openbot.flutter_native_widgets.GLANCE_RECEIVER"

        fun statusKey(id: String) = "fnw:status:$id"

        fun snapshotKey(id: String) = "fnw:snapshot:$id"
    }
}
