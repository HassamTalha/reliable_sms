package com.hassamtalha.reliable_sms

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.telephony.SmsManager
import android.telephony.SmsMessage
import android.telephony.SubscriptionManager
import androidx.core.content.ContextCompat
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class ReliableSmsPlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    private lateinit var context: Context
    private lateinit var channel: MethodChannel

    /** Messages whose delivery report may still come. */
    private val messages = LinkedHashMap<Int, OutgoingSms>()

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        // The application context keeps this usable from a service with no activity.
        context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, "com.hassamtalha.reliable_sms")
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        messages.values.forEach(OutgoingSms::forget)
        messages.clear()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "canSend" -> result.success(canSend())
            "countParts" -> result.success(SmsMessage.calculateLength(call.argument<String>("text")!!, false)[0])
            "simCards" -> simCards(result)
            "send" -> send(call, result)
            "delivery" -> delivery(call, result)
            else -> result.notImplemented()
        }
    }

    private fun canSend() = context.packageManager.hasSystemFeature(PackageManager.FEATURE_TELEPHONY)

    private fun may(permission: String) =
        ContextCompat.checkSelfPermission(context, permission) == PackageManager.PERMISSION_GRANTED

    // Checked just before, in a way that lint does not recognise.
    @SuppressLint("MissingPermission")
    private fun simCards(result: MethodChannel.Result) {
        if (!canSend()) return result.success(emptyList<Any>())
        if (!may(Manifest.permission.READ_PHONE_STATE)) return result.error("noPermission", null, null)
        val cards = context.getSystemService(SubscriptionManager::class.java).activeSubscriptionInfoList.orEmpty()
        val default = SubscriptionManager.getDefaultSmsSubscriptionId()
        result.success(
            cards.map {
                mapOf(
                    "id" to it.subscriptionId,
                    "slot" to it.simSlotIndex,
                    "name" to it.displayName?.toString().orEmpty(),
                    "carrier" to it.carrierName?.toString().orEmpty(),
                    "isDefault" to (it.subscriptionId == default),
                )
            },
        )
    }

    private fun send(call: MethodCall, result: MethodChannel.Result) {
        val to = call.argument<String>("to")!!
        val text = call.argument<String>("text")!!
        val sim = call.argument<Int>("sim")
        if (!canSend()) return result.error("notSupported", null, null)
        if (!may(Manifest.permission.SEND_SMS)) return result.error("noPermission", null, null)

        val message = OutgoingSms(context)
        try {
            message.send(smsManager(sim), to, text, call.argument<Int>("timeout")!!.toLong()) { failure ->
                if (failure != null) {
                    messages.remove(message.id)?.forget()
                    result.error(failure.reason, null, failure.code)
                } else {
                    result.success(message.id)
                }
            }
            messages[message.id] = message
            // Nobody waits for reports of messages this old.
            if (messages.size > MOST_MESSAGES) messages.remove(messages.keys.first())?.forget()
        } catch (error: RuntimeException) {
            message.forget()
            val reason = when (error) {
                is IllegalArgumentException -> "badNumber"
                is SecurityException -> "noPermission"
                is UnsupportedOperationException -> "notSupported"
                else -> "unknown"
            }
            result.error(reason, error.message, null)
        }
    }

    private fun delivery(call: MethodCall, result: MethodChannel.Result) {
        val message = messages[call.argument<Int>("id")!!] ?: return result.success("unknown")
        message.whenDelivered(call.argument<Int>("timeout")!!.toLong()) { result.success(it) }
    }

    @Suppress("DEPRECATION")
    private fun smsManager(sim: Int?): SmsManager = when {
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.S -> {
            val manager = context.getSystemService(SmsManager::class.java)
            if (sim == null) manager else manager.createForSubscriptionId(sim)
        }
        sim == null -> SmsManager.getDefault()
        else -> SmsManager.getSmsManagerForSubscriptionId(sim)
    }

    private companion object {
        const val MOST_MESSAGES = 200
    }
}
