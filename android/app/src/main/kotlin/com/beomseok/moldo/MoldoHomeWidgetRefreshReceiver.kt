package com.beomseok.moldo

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

internal object HomeWidgetRefreshAction {
    fun shouldRefresh(action: String?): Boolean =
        action == Intent.ACTION_BOOT_COMPLETED ||
            action == Intent.ACTION_MY_PACKAGE_REPLACED
}

/** Refreshes retained widget data after reboot or an in-place app update. */
class MoldoHomeWidgetRefreshReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (HomeWidgetRefreshAction.shouldRefresh(intent.action)) {
            MoldoHomeWidgetProvider.refreshAll(context)
        }
    }
}
