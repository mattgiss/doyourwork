package com.doyourwork.app.ui

import android.graphics.Bitmap
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.detectTransformGestures
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.DialogWindowProvider
import com.doyourwork.app.engine.PhotoCrop
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * "Move and scale", full screen, after a selfie is taken or a photo chosen: the photo on black
 * under a 55% black veil with a circle cut out of it: the screen's width less 48 across upright, and
 * sideways as big as fits below the bar.
 * Pinch to zoom (1 to 4 times), drag to move, double tap for 1 or 2 times; the photo always covers
 * the circle ([PhotoCrop] keeps it there). "Use photo" hands back the square around the circle, in
 * the picture's pixels. As on iOS (`PhotoCropView`).
 */
/** The Cancel / Move and scale / Use photo bar's height, kept clear of the circle. */
private val BAR_HEIGHT = 56.dp

@Composable
fun PhotoCropScreen(picture: Bitmap, onCancel: () -> Unit, onUse: (PhotoCrop.Square) -> Unit) {
    val image = remember(picture) { picture.asImageBitmap() }
    val w = picture.width.toDouble()
    val h = picture.height.toDouble()
    var zoom by remember(picture) { mutableFloatStateOf(1f) }
    // How far the photo's centre is from the circle's, in pixels on screen.
    var offset by remember(picture) { mutableStateOf(Offset.Zero) }
    Dialog(onDismissRequest = onCancel, properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
        // A dialog's window is kept inside the status bar, the camera cutout and the navigation bar,
        // but asks for the whole screen's size, so sideways (the bar at the side) the screen spilled
        // off the edge with "Use photo" out of reach. Cover the whole screen, behind them too.
        val view = LocalView.current
        SideEffect {
            (view.parent as? DialogWindowProvider)?.window?.let { window ->
                window.setLayout(android.view.ViewGroup.LayoutParams.MATCH_PARENT, android.view.ViewGroup.LayoutParams.MATCH_PARENT)
                window.attributes = window.attributes.also { a ->
                    a.layoutInDisplayCutoutMode = android.view.WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
                    if (android.os.Build.VERSION.SDK_INT >= 30) a.fitInsetsTypes = 0
                }
            }
        }
        BoxWithConstraints(Modifier.fillMaxSize().background(Color.Black).testTag("photo-crop").semantics { contentDescription = "photo-crop" }) {
            // The circle sits in the middle of the screen, clear of the bar at the top (and the status
            // bar above it) and of the navigation bar or cutout, wherever they are: sideways the
            // height decides, upright the width, the screen's side less 48.
            val safe = WindowInsets.safeDrawing
            val dir = LocalLayoutDirection.current
            val circle = with(LocalDensity.current) {
                val side = max(safe.getLeft(this, dir), safe.getRight(this, dir)).toFloat()
                val top = safe.getTop(this) + BAR_HEIGHT.toPx()
                val ends = max(top, safe.getBottom(this).toFloat())
                min(maxWidth.toPx() - 2 * side - 48.dp.toPx(), maxHeight.toPx() - 2 * ends - 16.dp.toPx()).coerceAtLeast(1f)
            }.toDouble()
            fun clamped(z: Float, o: Offset): Offset {
                val (x, y) = PhotoCrop.clamp(w, h, circle, z.toDouble(), o.x.toDouble(), o.y.toDouble())
                return Offset(x.toFloat(), y.toFloat())
            }
            // A zoom about the circle's centre: the offset grows with it, so what's in the middle stays there.
            fun zoomTo(z: Float, pan: Offset = Offset.Zero) {
                val next = z.coerceIn(PhotoCrop.MIN_ZOOM.toFloat(), PhotoCrop.MAX_ZOOM.toFloat())
                offset = clamped(next, offset * (next / zoom) + pan)
                zoom = next
            }
            Canvas(
                Modifier.fillMaxSize()
                    .pointerInput(picture, circle) { detectTransformGestures { _, pan, change, _ -> zoomTo(zoom * change, pan) } }
                    .pointerInput(picture, circle) { detectTapGestures(onDoubleTap = { zoomTo(if (zoom > 1.01f) 1f else 2f) }) },
            ) {
                val s = PhotoCrop.scale(w, h, circle, zoom.toDouble())
                val shown = IntSize((w * s).roundToInt(), (h * s).roundToInt())
                drawImage(
                    image, srcOffset = IntOffset.Zero, srcSize = IntSize(picture.width, picture.height),
                    dstOffset = IntOffset((center.x + offset.x - shown.width / 2f).roundToInt(), (center.y + offset.y - shown.height / 2f).roundToInt()),
                    dstSize = shown, filterQuality = FilterQuality.Medium,
                )
                val r = circle.toFloat() / 2
                val veil = Path().apply {
                    fillType = PathFillType.EvenOdd
                    addRect(Rect(Offset.Zero, size))
                    addOval(Rect(center, r))
                }
                drawPath(veil, Color.Black.copy(alpha = 0.55f))
            }
            Row(Modifier.fillMaxWidth().windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Top + WindowInsetsSides.Horizontal)).padding(horizontal = 8.dp, vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                TextButton(onClick = onCancel) { Text("Cancel", color = Color.White, fontSize = 17.sp) }
                Spacer(Modifier.weight(1f))
                Text("Move and scale", color = Color.White, fontWeight = FontWeight.SemiBold, fontSize = 17.sp)
                Spacer(Modifier.weight(1f))
                TextButton(onClick = { onUse(PhotoCrop.square(w, h, circle, zoom.toDouble(), offset.x.toDouble(), offset.y.toDouble())) },
                    modifier = Modifier.testTag("photo-use")) {
                    Text("Use photo", color = Color.White, fontWeight = FontWeight.Bold, fontSize = 17.sp)
                }
            }
        }
    }
}
