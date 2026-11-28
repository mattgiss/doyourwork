package com.doyourwork.app.engine

import kotlin.math.min

/**
 * The maths behind "Move and scale": which square of a photo ends up in the circle. The photo is
 * [width] × [height] pixels; the circle is [diameter] across (in whatever unit the screen uses);
 * [zoom] is 1 when the photo's short side just fills the circle; the offset is how far the photo's
 * centre has been moved from the circle's centre, in the same unit as the circle. The same on iOS
 * (`PhotoCrop.swift`).
 */
object PhotoCrop {
    const val MIN_ZOOM = 1.0
    const val MAX_ZOOM = 4.0

    /** The square of the photo that's kept, in pixels: its top-left corner and its side. */
    data class Square(val left: Double, val top: Double, val side: Double)

    /** How many screen units one photo pixel takes: the short side fills the circle at zoom 1. */
    fun scale(width: Double, height: Double, diameter: Double, zoom: Double): Double =
        if (width <= 0 || height <= 0) 1.0 else diameter / min(width, height) * zoom.coerceIn(MIN_ZOOM, MAX_ZOOM)

    /**
     * The offset kept so the photo still covers the circle: a drag stops where an edge of the photo
     * would come inside it.
     */
    fun clamp(width: Double, height: Double, diameter: Double, zoom: Double, dx: Double, dy: Double): Pair<Double, Double> {
        val s = scale(width, height, diameter, zoom)
        val maxX = maxOf(0.0, (width * s - diameter) / 2)
        val maxY = maxOf(0.0, (height * s - diameter) / 2)
        return dx.coerceIn(-maxX, maxX) to dy.coerceIn(-maxY, maxY)
    }

    /**
     * What's in the circle: a square of side diameter ÷ scale pixels, centred where the circle's
     * centre falls on the photo. Moving the photo right shows more of its left, so the centre goes
     * the other way to the offset.
     */
    fun square(width: Double, height: Double, diameter: Double, zoom: Double, dx: Double, dy: Double): Square {
        val s = scale(width, height, diameter, zoom)
        val (cx, cy) = clamp(width, height, diameter, zoom, dx, dy)
        val side = diameter / s
        val centreX = width / 2 - cx / s
        val centreY = height / 2 - cy / s
        return Square(centreX - side / 2, centreY - side / 2, side)
    }
}
