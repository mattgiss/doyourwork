package com.doyourwork.app.ui

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri

/**
 * The two games DOYOURWORK used to have built in, now apps of their own. A game's button only shows
 * once that game is installed (`isInstalled`); opening it launches the game. If it has gone since,
 * its Play Store page opens instead (the Play app, or the website when there's no Play app).
 * Nothing is passed to the game: it stands alone. As on iOS (`GameApp`).
 *
 * Seeing whether another app is installed needs its package in the manifest's `<queries>`.
 */
enum class GameApp(val packageName: String) {
    CLEAR_THE_GRID("com.doyourwork.cleargrid"),
    EAT_THE_PREY("com.doyourwork.eattheprey");

    fun isInstalled(context: Context): Boolean =
        context.packageManager.getLaunchIntentForPackage(packageName) != null

    fun open(context: Context) {
        val launch = context.packageManager.getLaunchIntentForPackage(packageName)
        if (launch != null) {
            context.startActivity(launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            return
        }
        val market = Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$packageName")).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            context.startActivity(market)
        } catch (_: ActivityNotFoundException) {
            context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://play.google.com/store/apps/details?id=$packageName"))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
    }
}
