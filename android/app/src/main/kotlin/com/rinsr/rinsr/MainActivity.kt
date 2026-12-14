package com.rinsr.rinsr

import android.Manifest
import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.telephony.SmsManager
import android.telephony.SubscriptionManager
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val TAG = "RinsrSms"
        private const val CHANNEL = "com.rinsr.rinsr/sms"
        private const val REQ_SEND_SMS = 9001
        private const val SMS_TIMEOUT_MS = 12000L
    }

    private var pendingMobile: String? = null
    private var pendingMessage: String? = null
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var requestSeq = 0
    private val activeReceivers = mutableSetOf<BroadcastReceiver>()

    override fun onDestroy() {
        for (receiver in activeReceivers.toList()) {
            try {
                unregisterReceiver(receiver)
            } catch (_: IllegalArgumentException) {
            }
        }
        activeReceivers.clear()
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "ensurePermission" -> {
                        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M ||
                            checkSelfPermission(Manifest.permission.SEND_SMS) == PackageManager.PERMISSION_GRANTED
                        ) {
                            result.success(true)
                            return@setMethodCallHandler
                        }
                        if (pendingPermissionResult != null) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        pendingMobile = null
                        pendingMessage = null
                        pendingPermissionResult = result
                        requestPermissions(arrayOf(Manifest.permission.SEND_SMS), REQ_SEND_SMS)
                    }

                    "sendSms" -> {
                        val mobile = call.argument<String>("mobile")?.trim().orEmpty()
                        val message = call.argument<String>("message")?.trim().orEmpty()
                        if (mobile.isEmpty() || message.isEmpty()) {
                            result.success(
                                mapOf(
                                    "success" to false,
                                    "error" to "Mobile number and message are required."
                                )
                            )
                            return@setMethodCallHandler
                        }

                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M &&
                            checkSelfPermission(Manifest.permission.SEND_SMS) != PackageManager.PERMISSION_GRANTED
                        ) {
                            if (pendingPermissionResult != null) {
                                result.success(
                                    mapOf(
                                        "success" to false,
                                        "error" to "SMS permission request already in progress."
                                    )
                                )
                                return@setMethodCallHandler
                            }
                            pendingMobile = mobile
                            pendingMessage = message
                            pendingPermissionResult = result
                            requestPermissions(arrayOf(Manifest.permission.SEND_SMS), REQ_SEND_SMS)
                            return@setMethodCallHandler
                        }

                        sendViaSim(mobile, message, result)
                    }

                    else -> result.notImplemented()
                }
            }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQ_SEND_SMS) return

        val result = pendingPermissionResult ?: return
        val mobile = pendingMobile
        val message = pendingMessage
        pendingPermissionResult = null
        pendingMobile = null
        pendingMessage = null

        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        if (mobile == null || message == null) {
            result.success(granted)
            return
        }
        if (!granted) {
            result.success(
                mapOf(
                    "success" to false,
                    "error" to "Allow SMS permission on this phone to send SMS via your SIM."
                )
            )
            return
        }

        sendViaSim(mobile, message, result)
    }

    private fun sendViaSim(mobile: String, message: String, result: MethodChannel.Result) {
        val smsManager = resolveSmsManager()
        if (smsManager == null) {
            result.success(
                mapOf(
                    "success" to false,
                    "error" to "No SIM SMS service is available on this device."
                )
            )
            return
        }

        val action = "com.rinsr.rinsr.SMS_SENT_${++requestSeq}"
        val handler = Handler(Looper.getMainLooper())
        val parts = smsManager.divideMessage(message)
        var remainingParts = parts.size.coerceAtLeast(1)
        var completed = false
        var timeoutRunnable: Runnable? = null

        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                Log.d(TAG, "onReceive action=$action resultCode=$resultCode remaining=$remainingParts")
                if (completed) return
                if (resultCode != Activity.RESULT_OK) {
                    completed = true
                    timeoutRunnable?.let { handler.removeCallbacks(it) }
                    activeReceivers.remove(this)
                    try {
                        unregisterReceiver(this)
                    } catch (_: IllegalArgumentException) {
                    }
                    result.success(
                        mapOf(
                            "success" to false,
                            "error" to mapSmsError(resultCode)
                        )
                    )
                    return
                }
                remainingParts--
                if (remainingParts > 0) return

                completed = true
                timeoutRunnable?.let { handler.removeCallbacks(it) }
                activeReceivers.remove(this)
                try {
                    unregisterReceiver(this)
                } catch (_: IllegalArgumentException) {
                }
                result.success(mapOf("success" to true))
            }
        }

        val filter = IntentFilter(action)
        activeReceivers.add(receiver)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag")
            registerReceiver(receiver, filter)
        }

        val pendingFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }

        timeoutRunnable = Runnable {
            if (completed) return@Runnable
            Log.w(TAG, "SMS send timeout for action=$action")
            completed = true
            activeReceivers.remove(receiver)
            try {
                unregisterReceiver(receiver)
            } catch (_: IllegalArgumentException) {
            }
            result.success(
                mapOf(
                    "success" to false,
                    "error" to "SMS timed out waiting for SIM carrier confirmation. Check signal and load balance."
                )
            )
        }
        handler.postDelayed(timeoutRunnable, SMS_TIMEOUT_MS)

        try {
            Log.d(TAG, "Sending SMS to $mobile parts=${parts.size}")
            if (parts.size > 1) {
                val sentIntents = ArrayList<PendingIntent>(parts.size)
                for (i in parts.indices) {
                    val partIntent = PendingIntent.getBroadcast(
                        this,
                        ++requestSeq,
                        Intent(action).setPackage(packageName),
                        pendingFlags
                    )
                    sentIntents.add(partIntent)
                }
                smsManager.sendMultipartTextMessage(mobile, null, parts, sentIntents, null)
            } else {
                val sentIntent = PendingIntent.getBroadcast(
                    this,
                    ++requestSeq,
                    Intent(action).setPackage(packageName),
                    pendingFlags
                )
                smsManager.sendTextMessage(mobile, null, message, sentIntent, null)
            }
        } catch (e: SecurityException) {
            completed = true
            timeoutRunnable.let { handler.removeCallbacks(it) }
            activeReceivers.remove(receiver)
            try {
                unregisterReceiver(receiver)
            } catch (_: IllegalArgumentException) {
            }
            result.success(
                mapOf(
                    "success" to false,
                    "error" to "Allow SMS permission on this phone to send SMS via your SIM."
                )
            )
        } catch (e: Exception) {
            completed = true
            timeoutRunnable.let { handler.removeCallbacks(it) }
            activeReceivers.remove(receiver)
            try {
                unregisterReceiver(receiver)
            } catch (_: IllegalArgumentException) {
            }
            result.success(
                mapOf(
                    "success" to false,
                    "error" to (e.localizedMessage ?: "Failed to send SMS from SIM.")
                )
            )
        }
    }

    @Suppress("DEPRECATION")
    private fun resolveSmsManager(): SmsManager? {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val base = getSystemService(SmsManager::class.java)
            var subId = SmsManager.getDefaultSmsSubscriptionId()
            if (subId == SubscriptionManager.INVALID_SUBSCRIPTION_ID) {
                subId = SubscriptionManager.getDefaultSubscriptionId()
            }
            if (base != null && subId != SubscriptionManager.INVALID_SUBSCRIPTION_ID) {
                return base.createForSubscriptionId(subId)
            }
            return base ?: SmsManager.getDefault()
        }
        return SmsManager.getDefault()
    }

    private fun mapSmsError(code: Int): String = when (code) {
        SmsManager.RESULT_ERROR_RADIO_OFF ->
            "Mobile radio is off. Turn off airplane mode and try again."
        SmsManager.RESULT_ERROR_NO_SERVICE ->
            "No cellular signal or active SIM service found."
        SmsManager.RESULT_ERROR_NULL_PDU ->
            "SIM could not encode the SMS message."
        SmsManager.RESULT_ERROR_LIMIT_EXCEEDED ->
            "SMS rate limit reached on this device."
        else ->
            "Could not send SMS from SIM (code $code). Check load/signal and retry."
    }
}
