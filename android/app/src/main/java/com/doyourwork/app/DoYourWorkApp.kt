package com.doyourwork.app

import android.app.Application

/** Sets up push before anything else runs: Google can start the app just to hand over a push (PushService). */
class DoYourWorkApp : Application() {
    override fun onCreate() {
        super.onCreate()
        PushCenter.start(this)
    }
}
