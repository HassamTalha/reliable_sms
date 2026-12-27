package com.hassamtalha.reliable_sms

import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.telephony.SmsManager
import android.telephony.SmsMessage
import androidx.core.content.ContextCompat
import java.util.concurrent.atomic.AtomicInteger

internal class Failure(val reason: String, val code: Int? = null)

/**
 * One text message on its way out.
 *
 * A long text travels in several parts, and the phone reports on each part by itself. The message
 * counts as sent, or as delivered, when that is true for every part. Everything runs on the main
 * thread, so nothing here needs a lock.
 */
internal class OutgoingSms(private val context: Context) : BroadcastReceiver() {
    val id = lastId.incrementAndGet()

    private val main = Handler(Looper.getMainLooper())
    private val sentAction = "${context.packageName}.RELIABLE_SMS_SENT.$id"
    private val deliveredAction = "${context.packageName}.RELIABLE_SMS_DELIVERED.$id"
    private val unsent = HashSet<Int>()
    private val undelivered = HashSet<Int>()
    private var onSent: ((Failure?) -> Unit)? = null
    private var delivery: String? = null
    private val waiting = ArrayList<(String) -> Unit>()
    private var listening = false

    fun send(manager: SmsManager, to: String, text: String, timeout: Long, onSent: (Failure?) -> Unit) {
        val parts = manager.divideMessage(text)
        unsent += parts.indices
        undelivered += parts.indices
        this.onSent = onSent

        // These broadcasts come from the system through our own PendingIntents. No other app can send them.
        val filter = IntentFilter(sentAction).apply { addAction(deliveredAction) }
        ContextCompat.registerReceiver(context, this, filter, ContextCompat.RECEIVER_NOT_EXPORTED)
        listening = true

        manager.sendMultipartTextMessage(
            to,
            null,
            parts,
            ArrayList(parts.indices.map { intent(sentAction, it, changeable = false) }),
            // The phone puts the network's report into this one, so it must be allowed to change it.
            ArrayList(parts.indices.map { intent(deliveredAction, it, changeable = true) }),
        )
        main.postDelayed({ finishSending(Failure("timedOut")) }, timeout)
    }

    /** Answers "delivered", "failed" or, when no report came in time, "unknown". */
    fun whenDelivered(timeout: Long, answer: (String) -> Unit) {
        delivery?.let { return answer(it) }
        waiting += answer
        main.postDelayed({ if (waiting.remove(answer)) answer("unknown") }, timeout)
    }

    fun forget() {
        if (listening) context.unregisterReceiver(this)
        listening = false
        main.removeCallbacksAndMessages(null)
        waiting.toList().also { waiting.clear() }.forEach { it("unknown") }
    }

    override fun onReceive(receiverContext: Context, intent: Intent) {
        val part = intent.getIntExtra(PART, 0)
        if (intent.action == sentAction) {
            if (resultCode != Activity.RESULT_OK) return finishSending(failure(resultCode))
            unsent -= part
            if (unsent.isEmpty()) finishSending(null)
        } else {
            when (reportOf(intent)) {
                Report.DELIVERED -> {
                    undelivered -= part
                    if (undelivered.isEmpty()) finishDelivery("delivered")
                }
                Report.FAILED -> finishDelivery("failed")
                Report.NOT_SURE -> Unit
            }
        }
    }

    private fun finishSending(failure: Failure?) {
        val answer = onSent ?: return
        onSent = null
        answer(failure)
    }

    private fun finishDelivery(state: String) {
        if (delivery != null) return
        delivery = state
        waiting.toList().also { waiting.clear() }.forEach { it(state) }
        if (onSent == null) forget()
    }

    private fun intent(action: String, part: Int, changeable: Boolean): PendingIntent {
        val intent = Intent(action).setPackage(context.packageName).putExtra(PART, part)
        val flag = when {
            !changeable -> PendingIntent.FLAG_IMMUTABLE
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.S -> PendingIntent.FLAG_MUTABLE
            else -> 0
        }
        return PendingIntent.getBroadcast(context, part, intent, PendingIntent.FLAG_UPDATE_CURRENT or flag)
    }

    private enum class Report { DELIVERED, NOT_SURE, FAILED }

    /**
     * Reads the status that the network sent, as 3GPP TS 23.040 section 9.2.3.15 describes it.
     * Only 0 means that the other phone has the message. "Passed on, no way to know" is not enough.
     */
    private fun reportOf(intent: Intent): Report {
        val format = intent.getStringExtra("format")
        val pdu = intent.getByteArrayExtra("pdu")
        if (pdu == null || format != SmsMessage.FORMAT_3GPP) return Report.NOT_SURE
        val status = SmsMessage.createFromPdu(pdu, format)?.status ?: return Report.NOT_SURE
        return when {
            status == 0 -> Report.DELIVERED
            status < 0x40 -> Report.NOT_SURE
            else -> Report.FAILED
        }
    }

    private fun failure(code: Int) = Failure(
        when (code) {
            SmsManager.RESULT_ERROR_NO_SERVICE -> "noService"
            SmsManager.RESULT_ERROR_RADIO_OFF -> "airplaneMode"
            SmsManager.RESULT_ERROR_LIMIT_EXCEEDED -> "limitReached"
            SmsManager.RESULT_ERROR_FDN_CHECK_FAILURE,
            SmsManager.RESULT_ERROR_SHORT_CODE_NOT_ALLOWED,
            SmsManager.RESULT_ERROR_SHORT_CODE_NEVER_ALLOWED,
            -> "blocked"
            SmsManager.RESULT_NO_DEFAULT_SMS_APP -> "noDefaultSim"
            else -> "unknown"
        },
        code,
    )

    private companion object {
        const val PART = "part"

        // Starts somewhere else each time the app starts, so an old report cannot meet a new message.
        val lastId = AtomicInteger((System.currentTimeMillis() / 1000 % 1_000_000).toInt() * 1000)
    }
}
