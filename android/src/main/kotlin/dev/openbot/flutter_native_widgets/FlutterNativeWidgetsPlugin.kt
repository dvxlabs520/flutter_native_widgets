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
        val committed = prefs(ctx).edit().putLong(id, value).commit()
        if (!committed) {
            throw FlutterError(
                "write_failed",
                "No se pudo persistir el valor $value para $id en SharedPreferences.",
                id,
            )
        }
        reloadWidgets(ctx, id, value)
    }

    override fun read(id: String): Long? {
        val ctx = context ?: return null
        val prefs = prefs(ctx)
        return if (prefs.contains(id)) prefs.getLong(id, 0) else null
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
        // Vía convergente: los receivers generados exponen applyUpdate estático,
        // que escribe el estado Glance serializado por instancia. Sin ella,
        // varias escrituras seguidas podían componer frames en desorden y el
        // widget quedaba en un valor obsoleto. Si el receiver es antiguo y no
        // la tiene, se recurre al broadcast de siempre.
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
            // Receiver generado antes de la actualización convergente.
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
    }
}
