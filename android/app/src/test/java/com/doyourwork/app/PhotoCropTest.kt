package com.doyourwork.app

import com.doyourwork.app.engine.PhotoCrop
import org.junit.Assert.assertEquals
import org.junit.Test

/** "Move and scale": which square of the photo is kept. The same as iOS's PhotoCropTests. */
class PhotoCropTest {
    /** A phone's circle: a 393-point-wide screen less 48. */
    private val d = 345.0

    @Test fun zoomOneCentredIsTheMiddleSquare() {
        val sq = PhotoCrop.square(1200.0, 800.0, d, 1.0, 0.0, 0.0)
        assertEquals(800.0, sq.side, 1e-6)
        assertEquals(200.0, sq.left, 1e-6)
        assertEquals(0.0, sq.top, 1e-6)
    }

    @Test fun theOffsetStopsWhereAnEdgeWouldComeInsideTheCircle() {
        // At zoom 1 a landscape photo can only move sideways, and only until its edge meets the circle.
        val s = PhotoCrop.scale(1200.0, 800.0, d, 1.0)
        val maxX = (1200 * s - d) / 2
        val (x, y) = PhotoCrop.clamp(1200.0, 800.0, d, 1.0, 10_000.0, 50.0)
        assertEquals(maxX, x, 1e-9)
        assertEquals(0.0, y, 1e-9)
        val (x2, y2) = PhotoCrop.clamp(1200.0, 800.0, d, 1.0, -10_000.0, -50.0)
        assertEquals(-maxX, x2, 1e-9)
        assertEquals(0.0, y2, 1e-9)
        // Within the limits, an offset is left alone.
        assertEquals(20.0, PhotoCrop.clamp(1200.0, 800.0, d, 1.0, 20.0, 0.0).first, 1e-9)
        // Dragged all the way right, the circle shows the photo's left edge.
        val sq = PhotoCrop.square(1200.0, 800.0, d, 1.0, 10_000.0, 0.0)
        assertEquals(0.0, sq.left, 1e-6)
        assertEquals(800.0, sq.side, 1e-6)
        // All the way left, its right edge.
        val other = PhotoCrop.square(1200.0, 800.0, d, 1.0, -10_000.0, 0.0)
        assertEquals(1200.0, other.left + other.side, 1e-6)
    }

    @Test fun zoomTwoHalvesTheSide() {
        val sq = PhotoCrop.square(1200.0, 800.0, d, 2.0, 0.0, 0.0)
        assertEquals(400.0, sq.side, 1e-6)
        assertEquals(400.0, sq.left, 1e-6)
        assertEquals(200.0, sq.top, 1e-6)
        // Zoom stays between 1 and 4.
        assertEquals(800.0, PhotoCrop.square(1200.0, 800.0, d, 0.5, 0.0, 0.0).side, 1e-6)
        assertEquals(200.0, PhotoCrop.square(1200.0, 800.0, d, 9.0, 0.0, 0.0).side, 1e-6)
    }

    @Test fun aPortraitPhotoMovesUpAndDown() {
        val sq = PhotoCrop.square(600.0, 900.0, d, 1.0, 0.0, 0.0)
        assertEquals(600.0, sq.side, 1e-6)
        assertEquals(0.0, sq.left, 1e-6)
        assertEquals(150.0, sq.top, 1e-6)
        // Moving it down 30 points shows more of the top: 30 ÷ scale pixels.
        val s = PhotoCrop.scale(600.0, 900.0, d, 1.0)
        val moved = PhotoCrop.square(600.0, 900.0, d, 1.0, 40.0, 30.0)
        assertEquals(0.0, moved.left, 1e-6)
        assertEquals(150.0 - 30 / s, moved.top, 1e-6)
        // Dragged right down, the top edge, and no further.
        assertEquals(0.0, PhotoCrop.square(600.0, 900.0, d, 1.0, 0.0, 10_000.0).top, 1e-6)
    }
}
