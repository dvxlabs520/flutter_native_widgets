package dev.openbot.flutter_native_widgets_example.widgets

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.layout.Alignment
import androidx.glance.layout.Column
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.padding
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle

// GENERATED — flutter_native_widgets 0.1.0, counter
// 'flutter_native_widgets.counter' (int, 0..99, initially 0).
class CounterWidget : GlanceAppWidget() {

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent {
            Content(context)
        }
    }

    @Composable
    private fun Content(context: Context) {
        val value = context
            .getSharedPreferences(PREFS_FILE, Context.MODE_PRIVATE)
            .getLong(COUNTER_ID, INITIAL_VALUE)
        Column(
            modifier = GlanceModifier
                .fillMaxSize()
                .background(Color(0xFFF5F5F5))
                .padding(16.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = value.toString(),
                style = TextStyle(fontSize = 48.sp, fontWeight = FontWeight.Bold),
            )
            Text(text = "Contador", style = TextStyle(fontSize = 14.sp))
        }
    }

    companion object {
        const val PREFS_FILE = "flutter_native_widgets"
        const val COUNTER_ID = "flutter_native_widgets.counter"
        const val INITIAL_VALUE = 0L
    }
}
