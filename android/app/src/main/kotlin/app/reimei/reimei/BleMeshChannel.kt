@file:Suppress("DEPRECATION", "OVERRIDE_DEPRECATION")

package app.reimei.reimei

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCallback
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothGattDescriptor
import android.bluetooth.BluetoothGattServer
import android.bluetooth.BluetoothGattServerCallback
import android.bluetooth.BluetoothGattService
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.bluetooth.BluetoothStatusCodes
import android.bluetooth.le.AdvertiseCallback
import android.bluetooth.le.AdvertiseData
import android.bluetooth.le.AdvertiseSettings
import android.bluetooth.le.BluetoothLeAdvertiser
import android.bluetooth.le.BluetoothLeScanner
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanFilter
import android.bluetooth.le.ScanResult
import android.bluetooth.le.ScanSettings
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ParcelUuid
import android.os.SystemClock
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.ArrayDeque
import java.util.UUID
import kotlin.random.Random

/**
 * Foreground, one-hop transport only. Envelope bytes remain opaque; Dart owns reassembly.
 * All mutable state, platform calls and Flutter results are confined to the main looper.
 */
// Lint cannot follow the checks/exception handling through guarded(), dispatch() and safe().
// Startup and every guarded operation check permissions; cleanup tolerates revocation.
@SuppressLint("MissingPermission")
class BleMeshChannel(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    companion object {
        private const val PERMISSIONS_REQUEST = 4821
        private const val MAX_PEERS_PER_ROLE = 4
        private const val MAX_ATTEMPT_CACHE = 128
        private const val RETRY_DELAY_MS = 30_000L
        private const val SETUP_TIMEOUT_MS = 20_000L
        private const val CHUNK_TIMEOUT_MS = 15_000L
        private const val MAX_ENVELOPE = 65_536
        private const val MAX_SEND_JOBS = 16
        private const val HEADER_SIZE = 12
        private val CCCD = UUID.fromString("00002902-0000-1000-8000-00805f9b34fb")
        // These are inlined strings, and are never requested/checked on pre-31 devices.
        @SuppressLint("InlinedApi")
        private val PERMISSIONS = arrayOf(
            Manifest.permission.BLUETOOTH_SCAN,
            Manifest.permission.BLUETOOTH_CONNECT,
            Manifest.permission.BLUETOOTH_ADVERTISE,
        )

        private fun frame(bytes: ByteArray, transferId: Int, offset: Int, mtu: Int): ByteArray {
            // Android 14 may negotiate 517 even when 512 was requested. An
            // attribute value is still limited to 512 bytes.
            val length = minOf(minOf(mtu - 3, 512) - HEADER_SIZE, bytes.size - offset)
            return ByteBuffer.allocate(HEADER_SIZE + length).order(ByteOrder.BIG_ENDIAN)
                .putInt(transferId).putInt(bytes.size).putInt(offset)
                .put(bytes, offset, length).array()
        }
    }

    private class Peer(val device: BluetoothDevice, val id: String) {
        var gatt: BluetoothGatt? = null // null denotes the server role
        var characteristic: BluetoothGattCharacteristic? = null
        var mtu = 23
        var ready = false
        var phase = "connecting"
        var setupTimeout: Runnable? = null
    }

    private class SendJob(
        val bytes: ByteArray,
        val transferId: Int,
        val targets: List<Peer>,
        val result: MethodChannel.Result,
    ) {
        var target = 0
        var offset = 0
        var successes = 0
        var settled = false
    }

    private val main = Handler(Looper.getMainLooper())
    private val methods = MethodChannel(messenger, "app.reimei/mesh")
    private val events = EventChannel(messenger, "app.reimei/mesh/events")
    private var sink: EventChannel.EventSink? = null
    private var state = "stopped"
    private var message: String? = null
    private var disposed = false
    private var running = false
    private var generation = 0
    private var serviceUuid: UUID? = null
    private var characteristicUuid: UUID? = null
    private var server: BluetoothGattServer? = null
    private var serverCharacteristic: BluetoothGattCharacteristic? = null
    private var scanner: BluetoothLeScanner? = null
    private var advertiser: BluetoothLeAdvertiser? = null
    private var scanCallback: ScanCallback? = null
    private var advertiseCallback: AdvertiseCallback? = null
    private var startResult: MethodChannel.Result? = null
    private var permissionResult: MethodChannel.Result? = null
    private var startTimeout: Runnable? = null
    private var receiverRegistered = false
    private val clients = linkedMapOf<String, Peer>()
    private val peripherals = linkedMapOf<String, Peer>()
    // Bounded cooldown also prevents repeated connection attempts on every scan result.
    private val attempts = linkedMapOf<String, Long>()
    private val jobs = ArrayDeque<SendJob>()
    private var activeJob: SendJob? = null
    private var awaitingPeer: Peer? = null
    private var awaitingLength = 0
    private var chunkTimeout: Runnable? = null
    private var nextTransfer = Random.nextInt()

    private val radioReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (running && intent?.action == BluetoothAdapter.ACTION_STATE_CHANGED &&
                intent.getIntExtra(BluetoothAdapter.EXTRA_STATE, -1) != BluetoothAdapter.STATE_ON
            ) {
                failTransport("radio_error", "Bluetooth désactivé. Activez-le dans les réglages.")
            }
        }
    }

    private val healthCheck = object : Runnable {
        override fun run() {
            if (!running || disposed) return
            guarded {
                if (!hasPermissions()) {
                    failTransport("permission_denied", "Autorisations Bluetooth manquantes.")
                } else if (activity.getSystemService(BluetoothManager::class.java)?.adapter?.isEnabled != true) {
                    failTransport("radio_error", "Bluetooth désactivé. Activez-le dans les réglages.")
                } else {
                    main.postDelayed(this, 2_000)
                }
            }
        }
    }

    init {
        methods.setMethodCallHandler(this)
        events.setStreamHandler(this)
    }

    private fun hasPermissions(): Boolean =
        Build.VERSION.SDK_INT >= 31 &&
            PERMISSIONS.all { activity.checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (disposed) {
            result.error("radio_error", "Transport Bluetooth fermé.", null)
            return
        }
        when (call.method) {
            "requestPermissions" -> requestPermissions(result)
            "start" -> start(call, result)
            "stop" -> {
                shutdown("radio_error", "Transport Bluetooth arrêté.")
                setState("stopped")
                result.success(null)
            }
            "send" -> send(call, result)
            else -> result.notImplemented()
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        sink = events
        emitState()
    }

    override fun onCancel(arguments: Any?) {
        sink = null
    }

    private fun requestPermissions(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 31) {
            setState("error", "Android 12 ou ultérieur est nécessaire.")
            result.error("radio_error", "Le transport sans localisation nécessite Android 12 ou ultérieur.", null)
            return
        }
        if (hasPermissions()) {
            result.success(true)
            return
        }
        if (permissionResult != null) {
            result.error("radio_error", "Demande d’autorisations déjà en cours.", null)
            return
        }
        permissionResult = result
        try {
            activity.requestPermissions(PERMISSIONS, PERMISSIONS_REQUEST)
        } catch (_: Exception) {
            permissionResult = null
            result.success(false)
            setState("permissionDenied", "Autorisations Bluetooth manquantes.")
        }
    }

    fun onPermissionsResult(requestCode: Int) {
        if (requestCode != PERMISSIONS_REQUEST) return
        val result = permissionResult ?: return
        permissionResult = null
        val granted = hasPermissions()
        if (!granted) {
            if (running) failTransport("permission_denied", "Autorisations Bluetooth refusées.")
            else setState("permissionDenied", "Autorisations Bluetooth refusées.")
        }
        result.success(granted)
    }

    private fun start(call: MethodCall, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 31) {
            result.error("radio_error", "Le transport sans localisation nécessite Android 12 ou ultérieur.", null)
            setState("error", "Android 12 ou ultérieur est nécessaire.")
            return
        }
        val requestedService: UUID
        val requestedCharacteristic: UUID
        try {
            requestedService = UUID.fromString(call.argument<String>("serviceUuid"))
            requestedCharacteristic = UUID.fromString(call.argument<String>("characteristicUuid"))
        } catch (_: Exception) {
            result.error("radio_error", "Identifiants de service Bluetooth invalides.", null)
            return
        }
        if (!hasPermissions()) {
            if (running) shutdown("permission_denied", "Autorisations Bluetooth manquantes.")
            setState("permissionDenied", "Autorisez Bluetooth avant de démarrer.")
            result.error("permission_denied", "Autorisations Bluetooth manquantes.", null)
            return
        }
        if (running && serviceUuid == requestedService && characteristicUuid == requestedCharacteristic) {
            if (startResult != null) result.error("radio_error", "Démarrage Bluetooth en cours.", null)
            else result.success(null)
            return
        }
        shutdown("radio_error", "Transport Bluetooth redémarré.")
        startResult = result
        guarded {
            val manager = activity.getSystemService(BluetoothManager::class.java)
            val adapter = manager?.adapter
            if (!activity.packageManager.hasSystemFeature(PackageManager.FEATURE_BLUETOOTH_LE) ||
                adapter == null
            ) {
                failTransport("radio_error", "Bluetooth LE indisponible sur cet appareil.")
                return@guarded
            }
            if (!adapter.isEnabled) {
                failTransport("radio_error", "Bluetooth désactivé. Activez-le dans les réglages.")
                return@guarded
            }
            if (!adapter.isMultipleAdvertisementSupported) {
                failTransport("radio_error", "Le mode périphérique Bluetooth LE n’est pas pris en charge.")
                return@guarded
            }
            advertiser = adapter.bluetoothLeAdvertiser
            scanner = adapter.bluetoothLeScanner
            if (advertiser == null || scanner == null) {
                failTransport("radio_error", "Émission ou recherche Bluetooth LE indisponible.")
                return@guarded
            }
            running = true
            serviceUuid = requestedService
            characteristicUuid = requestedCharacteristic
            val session = generation
            server = manager.openGattServer(activity, serverCallbacks(session))
            val characteristic = BluetoothGattCharacteristic(
                requestedCharacteristic,
                BluetoothGattCharacteristic.PROPERTY_WRITE or BluetoothGattCharacteristic.PROPERTY_INDICATE,
                BluetoothGattCharacteristic.PERMISSION_WRITE,
            )
            characteristic.addDescriptor(
                BluetoothGattDescriptor(
                    CCCD,
                    BluetoothGattDescriptor.PERMISSION_READ or BluetoothGattDescriptor.PERMISSION_WRITE,
                ),
            )
            serverCharacteristic = characteristic
            val service = BluetoothGattService(requestedService, BluetoothGattService.SERVICE_TYPE_PRIMARY)
            service.addCharacteristic(characteristic)
            if (server?.addService(service) != true) {
                failTransport("radio_error", "Impossible de créer le service Bluetooth.")
                return@guarded
            }
            val filter = IntentFilter(BluetoothAdapter.ACTION_STATE_CHANGED)
            if (Build.VERSION.SDK_INT >= 33) {
                // This protected broadcast may originate from the privileged Bluetooth UID.
                activity.registerReceiver(radioReceiver, filter, Context.RECEIVER_EXPORTED)
            } else {
                activity.registerReceiver(radioReceiver, filter)
            }
            receiverRegistered = true
            startTimeout = Runnable {
                if (session == generation && startResult != null) {
                    failTransport("radio_error", "Délai de démarrage Bluetooth dépassé.")
                }
            }.also { main.postDelayed(it, SETUP_TIMEOUT_MS) }
            main.postDelayed(healthCheck, 2_000)
        }
    }

    private fun startDiscovery(session: Int) {
        if (scanCallback != null) return
        val advertising = object : AdvertiseCallback() {
            override fun onStartSuccess(settingsInEffect: AdvertiseSettings?) = dispatch(session) {
                startTimeout?.let(main::removeCallbacks)
                startTimeout = null
                val result = startResult
                startResult = null
                updateState()
                result?.success(null)
            }

            override fun onStartFailure(errorCode: Int) = dispatch(session) {
                failTransport("radio_error", "Impossible d’émettre le service Bluetooth (code $errorCode).")
            }
        }
        advertiseCallback = advertising
        advertiser!!.startAdvertising(
            AdvertiseSettings.Builder()
                .setAdvertiseMode(AdvertiseSettings.ADVERTISE_MODE_LOW_LATENCY)
                .setConnectable(true)
                .setTimeout(0)
                .build(),
            AdvertiseData.Builder()
                .addServiceUuid(ParcelUuid(serviceUuid!!))
                .setIncludeDeviceName(false)
                .build(),
            advertising,
        )
        val scanning = object : ScanCallback() {
            override fun onScanResult(callbackType: Int, result: ScanResult) = dispatch(session) {
                connect(result.device, session)
            }

            override fun onBatchScanResults(results: MutableList<ScanResult>) = dispatch(session) {
                results.forEach { connect(it.device, session) }
            }

            override fun onScanFailed(errorCode: Int) = dispatch(session) {
                failTransport("radio_error", "Recherche Bluetooth impossible (code $errorCode).")
            }
        }
        scanCallback = scanning
        scanner!!.startScan(
            listOf(ScanFilter.Builder().setServiceUuid(ParcelUuid(serviceUuid!!)).build()),
            ScanSettings.Builder().setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY).build(),
            scanning,
        )
        updateState()
    }

    private fun connect(device: BluetoothDevice, session: Int) {
        val address = device.address
        if (clients.containsKey(address) || clients.size >= MAX_PEERS_PER_ROLE) return
        val now = SystemClock.elapsedRealtime()
        if (attempts[address]?.let { now - it < RETRY_DELAY_MS } == true) return
        attempts.remove(address)
        attempts[address] = now
        while (attempts.size > MAX_ATTEMPT_CACHE) attempts.remove(attempts.keys.first())
        val peer = Peer(device, "c:$address")
        clients[address] = peer
        peer.gatt = device.connectGatt(activity, false, clientCallbacks(session), BluetoothDevice.TRANSPORT_LE)
        if (peer.gatt == null) {
            clients.remove(address)
            return
        }
        armSetupTimeout(peer)
    }

    private fun armSetupTimeout(peer: Peer) {
        peer.setupTimeout?.let(main::removeCallbacks)
        peer.setupTimeout = Runnable {
            if (!peer.ready && isCurrent(peer)) {
                guarded { dropPeer(peer) }
            }
        }.also { main.postDelayed(it, SETUP_TIMEOUT_MS) }
    }

    private fun clientCallbacks(session: Int) = object : BluetoothGattCallback() {
        override fun onConnectionStateChange(gatt: BluetoothGatt, status: Int, newState: Int) =
            dispatch(session) {
                val peer = client(gatt) ?: return@dispatch
                if (status != BluetoothGatt.GATT_SUCCESS || newState == BluetoothProfile.STATE_DISCONNECTED) {
                    dropPeer(peer)
                } else if (newState == BluetoothProfile.STATE_CONNECTED && peer.phase == "connecting") {
                    peer.phase = "mtu"
                    if (!gatt.requestMtu(512)) discover(peer)
                }
            }

        override fun onMtuChanged(gatt: BluetoothGatt, mtu: Int, status: Int) = dispatch(session) {
            val peer = client(gatt) ?: return@dispatch
            if (status == BluetoothGatt.GATT_SUCCESS) peer.mtu = mtu.coerceIn(23, 517)
            if (peer.phase == "mtu") discover(peer)
        }

        override fun onServicesDiscovered(gatt: BluetoothGatt, status: Int) = dispatch(session) {
            val peer = client(gatt) ?: return@dispatch
            if (peer.phase != "services") return@dispatch
            val characteristic = gatt.getService(serviceUuid)?.getCharacteristic(characteristicUuid)
            val cccd = characteristic?.getDescriptor(CCCD)
            val required = BluetoothGattCharacteristic.PROPERTY_WRITE or BluetoothGattCharacteristic.PROPERTY_INDICATE
            if (status != BluetoothGatt.GATT_SUCCESS || characteristic == null || cccd == null ||
                characteristic.properties and required != required ||
                !gatt.setCharacteristicNotification(characteristic, true)
            ) {
                dropPeer(peer)
                return@dispatch
            }
            peer.characteristic = characteristic
            peer.phase = "cccd"
            val accepted = if (Build.VERSION.SDK_INT >= 33) {
                gatt.writeDescriptor(cccd, BluetoothGattDescriptor.ENABLE_INDICATION_VALUE) ==
                    BluetoothStatusCodes.SUCCESS
            } else {
                cccd.value = BluetoothGattDescriptor.ENABLE_INDICATION_VALUE
                gatt.writeDescriptor(cccd)
            }
            if (!accepted) dropPeer(peer)
        }

        override fun onDescriptorWrite(gatt: BluetoothGatt, descriptor: BluetoothGattDescriptor, status: Int) =
            dispatch(session) {
                val peer = client(gatt) ?: return@dispatch
                if (peer.phase != "cccd" || descriptor.uuid != CCCD ||
                    descriptor.characteristic !== peer.characteristic
                ) return@dispatch
                if (status == BluetoothGatt.GATT_SUCCESS) markReady(peer) else dropPeer(peer)
            }

        override fun onCharacteristicWrite(
            gatt: BluetoothGatt,
            characteristic: BluetoothGattCharacteristic,
            status: Int,
        ) = dispatch(session) {
            val peer = client(gatt) ?: return@dispatch
            if (characteristic === peer.characteristic && awaitingPeer === peer) {
                if (status == BluetoothGatt.GATT_SUCCESS) chunkAcknowledged(peer) else dropPeer(peer)
            }
        }

        override fun onCharacteristicChanged(
            gatt: BluetoothGatt,
            characteristic: BluetoothGattCharacteristic,
            value: ByteArray,
        ) {
            val copy = value.copyOf()
            dispatch(session) {
                val peer = client(gatt) ?: return@dispatch
                if (characteristic === peer.characteristic) receive(peer, copy)
            }
        }

        override fun onCharacteristicChanged(gatt: BluetoothGatt, characteristic: BluetoothGattCharacteristic) {
            // Android 12 uses this overload; Android 13+ calls the value-bearing overload.
            onCharacteristicChanged(gatt, characteristic, characteristic.value ?: byteArrayOf())
        }
    }

    private fun discover(peer: Peer) {
        peer.phase = "services"
        if (peer.gatt?.discoverServices() != true) dropPeer(peer)
    }

    private fun client(gatt: BluetoothGatt): Peer? =
        clients.values.firstOrNull { it.gatt === gatt }

    private fun serverCallbacks(session: Int) = object : BluetoothGattServerCallback() {
        override fun onServiceAdded(status: Int, service: BluetoothGattService) = dispatch(session) {
            if (service.uuid != serviceUuid) return@dispatch
            if (status != BluetoothGatt.GATT_SUCCESS) {
                failTransport("radio_error", "Création du service Bluetooth impossible.")
            } else {
                startDiscovery(session)
            }
        }

        override fun onConnectionStateChange(device: BluetoothDevice, status: Int, newState: Int) =
            dispatch(session) {
                val address = device.address
                if (status != BluetoothGatt.GATT_SUCCESS || newState == BluetoothProfile.STATE_DISCONNECTED) {
                    peripherals[address]?.let { dropPeer(it) }
                } else if (newState == BluetoothProfile.STATE_CONNECTED && !peripherals.containsKey(address)) {
                    if (peripherals.size >= MAX_PEERS_PER_ROLE) {
                        server?.cancelConnection(device)
                    } else {
                        val peer = Peer(device, "s:$address")
                        peripherals[address] = peer
                        armSetupTimeout(peer)
                    }
                }
            }

        override fun onMtuChanged(device: BluetoothDevice, mtu: Int) = dispatch(session) {
            peripherals[device.address]?.mtu = mtu.coerceIn(23, 517)
        }

        override fun onDescriptorReadRequest(
            device: BluetoothDevice,
            requestId: Int,
            offset: Int,
            descriptor: BluetoothGattDescriptor,
        ) = dispatch(session) {
            val peer = peripherals[device.address]
            val valid = descriptor.uuid == CCCD && descriptor.characteristic === serverCharacteristic && peer != null
            val status = when {
                !valid -> BluetoothGatt.GATT_REQUEST_NOT_SUPPORTED
                offset != 0 -> BluetoothGatt.GATT_INVALID_OFFSET
                else -> BluetoothGatt.GATT_SUCCESS
            }
            val value = if (status == BluetoothGatt.GATT_SUCCESS) {
                if (peer!!.ready) BluetoothGattDescriptor.ENABLE_INDICATION_VALUE
                else BluetoothGattDescriptor.DISABLE_NOTIFICATION_VALUE
            } else null
            server?.sendResponse(device, requestId, status, 0, value)
        }

        override fun onDescriptorWriteRequest(
            device: BluetoothDevice,
            requestId: Int,
            descriptor: BluetoothGattDescriptor,
            preparedWrite: Boolean,
            responseNeeded: Boolean,
            offset: Int,
            value: ByteArray,
        ) {
            val copy = value.copyOf()
            dispatch(session) {
                val peer = peripherals[device.address]
                val enable = copy.contentEquals(BluetoothGattDescriptor.ENABLE_INDICATION_VALUE)
                val disable = copy.contentEquals(BluetoothGattDescriptor.DISABLE_NOTIFICATION_VALUE)
                val status = when {
                    preparedWrite -> BluetoothGatt.GATT_REQUEST_NOT_SUPPORTED
                    offset != 0 -> BluetoothGatt.GATT_INVALID_OFFSET
                    descriptor.uuid != CCCD || descriptor.characteristic !== serverCharacteristic || peer == null ->
                        BluetoothGatt.GATT_REQUEST_NOT_SUPPORTED
                    !enable && !disable -> BluetoothGatt.GATT_REQUEST_NOT_SUPPORTED
                    else -> BluetoothGatt.GATT_SUCCESS
                }
                val acknowledged = responseNeeded && server?.sendResponse(device, requestId, status, 0, null) == true
                if (status == BluetoothGatt.GATT_SUCCESS && peer != null) {
                    if (!acknowledged) dropPeer(peer)
                    else if (enable) markReady(peer)
                    else {
                        peer.ready = false
                        if (awaitingPeer === peer) {
                            // A late confirmation cannot safely be attributed to a future indication.
                            failTransport("radio_error", "Abonnement Bluetooth interrompu.")
                        } else {
                            armSetupTimeout(peer)
                            updateState()
                        }
                    }
                }
            }
        }

        override fun onCharacteristicWriteRequest(
            device: BluetoothDevice,
            requestId: Int,
            characteristic: BluetoothGattCharacteristic,
            preparedWrite: Boolean,
            responseNeeded: Boolean,
            offset: Int,
            value: ByteArray,
        ) {
            val copy = value.copyOf()
            dispatch(session) {
                val peer = peripherals[device.address]
                val status = when {
                    preparedWrite -> BluetoothGatt.GATT_REQUEST_NOT_SUPPORTED
                    offset != 0 -> BluetoothGatt.GATT_INVALID_OFFSET
                    characteristic !== serverCharacteristic || peer?.ready != true || !responseNeeded ->
                        BluetoothGatt.GATT_REQUEST_NOT_SUPPORTED
                    copy.size < HEADER_SIZE || copy.size > peer.mtu - 3 -> BluetoothGatt.GATT_INVALID_ATTRIBUTE_LENGTH
                    else -> BluetoothGatt.GATT_SUCCESS
                }
                val acknowledged = responseNeeded && server?.sendResponse(device, requestId, status, 0, null) == true
                if (status == BluetoothGatt.GATT_SUCCESS && peer != null) {
                    if (acknowledged) receive(peer, copy) else dropPeer(peer)
                }
            }
        }

        override fun onCharacteristicReadRequest(
            device: BluetoothDevice,
            requestId: Int,
            offset: Int,
            characteristic: BluetoothGattCharacteristic,
        ) = dispatch(session) {
            server?.sendResponse(device, requestId, BluetoothGatt.GATT_READ_NOT_PERMITTED, 0, null)
        }

        override fun onExecuteWrite(device: BluetoothDevice, requestId: Int, execute: Boolean) = dispatch(session) {
            server?.sendResponse(device, requestId, BluetoothGatt.GATT_REQUEST_NOT_SUPPORTED, 0, null)
        }

        override fun onNotificationSent(device: BluetoothDevice, status: Int) = dispatch(session) {
            val peer = peripherals[device.address] ?: return@dispatch
            if (awaitingPeer !== peer) return@dispatch
            if (status == BluetoothGatt.GATT_SUCCESS) chunkAcknowledged(peer)
            else dropPeer(peer)
        }
    }

    private fun markReady(peer: Peer) {
        peer.ready = true
        peer.phase = "ready"
        peer.setupTimeout?.let(main::removeCallbacks)
        peer.setupTimeout = null
        updateState()
    }

    private fun receive(peer: Peer, bytes: ByteArray) {
        if (!peer.ready || bytes.size < HEADER_SIZE || bytes.size > peer.mtu - 3) return
        sink?.success(mapOf("event" to "fragment", "peerId" to peer.id, "bytes" to bytes))
    }

    private fun send(call: MethodCall, result: MethodChannel.Result) {
        if (!hasPermissions()) {
            if (running) failTransport("permission_denied", "Autorisations Bluetooth manquantes.")
            else setState("permissionDenied", "Autorisations Bluetooth manquantes.")
            result.error("permission_denied", "Autorisations Bluetooth manquantes.", null)
            return
        }
        val bytes = (call.arguments as? Map<*, *>)?.get("bytes") as? ByteArray
        if (bytes == null || bytes.size > MAX_ENVELOPE) {
            result.error("radio_error", "Enveloppe Bluetooth invalide (maximum 65536 octets).", null)
            return
        }
        val peers = readyPeers()
        if (!running || peers.isEmpty()) {
            result.error("no_peer", "Aucun pair Bluetooth prêt.", null)
            return
        }
        if (jobs.size + (if (activeJob == null) 0 else 1) >= MAX_SEND_JOBS) {
            result.error("radio_error", "File d’envoi Bluetooth pleine.", null)
            return
        }
        jobs.add(SendJob(bytes.copyOf(), nextTransfer++, peers, result))
        guarded { pumpSend() }
    }

    private fun pumpSend() {
        if (awaitingPeer != null || !running) return
        if (activeJob == null) activeJob = jobs.pollFirst()
        val job = activeJob ?: return
        while (job.target < job.targets.size) {
            val peer = job.targets[job.target]
            if (!isCurrent(peer) || !peer.ready) {
                job.target++
                job.offset = 0
                continue
            }
            val frame = frame(job.bytes, job.transferId, job.offset, peer.mtu)
            awaitingPeer = peer
            awaitingLength = frame.size - HEADER_SIZE
            val accepted = if (peer.gatt != null) {
                val gatt = peer.gatt!!
                val characteristic = peer.characteristic!!
                if (Build.VERSION.SDK_INT >= 33) {
                    gatt.writeCharacteristic(
                        characteristic, frame, BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT,
                    ) == BluetoothStatusCodes.SUCCESS
                } else {
                    characteristic.writeType = BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT
                    characteristic.value = frame
                    gatt.writeCharacteristic(characteristic)
                }
            } else {
                val characteristic = serverCharacteristic!!
                if (Build.VERSION.SDK_INT >= 33) {
                    server!!.notifyCharacteristicChanged(peer.device, characteristic, true, frame) ==
                        BluetoothStatusCodes.SUCCESS
                } else {
                    characteristic.value = frame
                    server!!.notifyCharacteristicChanged(peer.device, characteristic, true)
                }
            }
            if (!accepted) {
                // Close before any retry: no stale callback may acknowledge another operation.
                dropPeer(peer)
                return
            }
            val session = generation
            chunkTimeout = Runnable {
                if (session == generation && activeJob === job && awaitingPeer === peer) {
                    guarded { dropPeer(peer) }
                }
            }.also { main.postDelayed(it, CHUNK_TIMEOUT_MS) }
            return
        }
        activeJob = null
        settle(job, if (job.successes > 0) null else "radio_error")
        // Post rather than recurse for a bounded stack even with many disconnected targets.
        main.post { guarded { pumpSend() } }
    }

    private fun chunkAcknowledged(peer: Peer) {
        if (awaitingPeer !== peer) return
        val job = activeJob ?: return
        chunkTimeout?.let(main::removeCallbacks)
        chunkTimeout = null
        awaitingPeer = null
        job.offset += awaitingLength
        if (job.offset == job.bytes.size) {
            job.successes++
            job.target++
            job.offset = 0
        }
        pumpSend()
    }

    private fun isCurrent(peer: Peer): Boolean =
        if (peer.gatt != null) clients[peer.device.address] === peer
        else peripherals[peer.device.address] === peer

    private fun dropPeer(peer: Peer) {
        if (!isCurrent(peer)) return
        val waiting = awaitingPeer === peer
        if (waiting && peer.gatt == null) {
            // Android's server confirmation callback has no connection/operation token. Closing
            // the entire server invalidates its callback generation before the address can reconnect.
            failTransport("radio_error", "Connexion Bluetooth interrompue pendant l’envoi.")
            return
        }
        peer.ready = false
        peer.setupTimeout?.let(main::removeCallbacks)
        peer.setupTimeout = null
        if (peer.gatt != null) {
            clients.remove(peer.device.address)
            safe { peer.gatt?.disconnect() }
            safe { peer.gatt?.close() }
        } else {
            peripherals.remove(peer.device.address)
            safe { server?.cancelConnection(peer.device) }
        }
        if (waiting) {
            chunkTimeout?.let(main::removeCallbacks)
            chunkTimeout = null
            awaitingPeer = null
            activeJob?.let {
                it.target++
                it.offset = 0
            }
        }
        updateState()
        if (waiting) pumpSend()
    }

    private fun readyPeers(): List<Peer> = (clients.values + peripherals.values).filter { it.ready }

    private fun settle(job: SendJob, error: String?) {
        if (job.settled) return
        job.settled = true
        // A later peer failure cannot undo a complete, acknowledged handoff
        // to an earlier peer in this job.
        if (error == null || job.successes > 0) job.result.success(null)
        else job.result.error(error, "Envoi Bluetooth interrompu ou non confirmé.", null)
    }

    private fun updateState() {
        if (running) setState(if (readyPeers().isEmpty()) "scanning" else "connected")
    }

    private fun setState(value: String, detail: String? = null) {
        state = value
        message = detail
        emitState()
    }

    private fun emitState() {
        val event = mutableMapOf<String, Any>(
            "event" to "state",
            "state" to state,
            // Both GATT roles may connect the same address. Count a device
            // once; fragment streams retain their role-specific ids.
            "peers" to readyPeers().map { it.device.address }.distinct(),
        )
        message?.let { event["message"] = it }
        sink?.success(event)
    }

    private fun dispatch(session: Int, block: () -> Unit) {
        main.post {
            if (!disposed && running && generation == session) guarded(block)
        }
    }

    private fun guarded(block: () -> Unit) {
        try {
            if (running && !hasPermissions()) {
                failTransport("permission_denied", "Autorisations Bluetooth manquantes.")
                return
            }
            block()
        } catch (_: SecurityException) {
            failTransport("permission_denied", "Autorisations Bluetooth manquantes.")
        } catch (_: Exception) {
            failTransport("radio_error", "Erreur du transport Bluetooth.")
        }
    }

    private inline fun safe(block: () -> Unit) {
        try {
            block()
        } catch (_: Exception) {
            // Cleanup is best effort, including after runtime permission revocation.
        }
    }

    private fun failTransport(code: String, detail: String) {
        shutdown(code, detail)
        setState(if (code == "permission_denied") "permissionDenied" else "error", detail)
    }

    private fun shutdown(code: String, detail: String) {
        running = false
        generation++
        main.removeCallbacks(healthCheck)
        startTimeout?.let(main::removeCallbacks)
        startTimeout = null
        chunkTimeout?.let(main::removeCallbacks)
        chunkTimeout = null
        awaitingPeer = null
        val pendingStart = startResult
        startResult = null
        pendingStart?.error(code, detail, null)
        activeJob?.let { settle(it, code) }
        activeJob = null
        while (jobs.isNotEmpty()) settle(jobs.removeFirst(), code)
        scanCallback?.let { callback -> safe { scanner?.stopScan(callback) } }
        advertiseCallback?.let { callback -> safe { advertiser?.stopAdvertising(callback) } }
        scanCallback = null
        advertiseCallback = null
        scanner = null
        advertiser = null
        for (peer in clients.values + peripherals.values) {
            peer.setupTimeout?.let(main::removeCallbacks)
            if (peer.gatt != null) {
                safe { peer.gatt?.disconnect() }
                safe { peer.gatt?.close() }
            } else {
                safe { server?.cancelConnection(peer.device) }
            }
        }
        clients.clear()
        peripherals.clear()
        attempts.clear()
        safe { server?.clearServices() }
        safe { server?.close() }
        server = null
        serverCharacteristic = null
        serviceUuid = null
        characteristicUuid = null
        if (receiverRegistered) safe { activity.unregisterReceiver(radioReceiver) }
        receiverRegistered = false
    }

    fun dispose() {
        if (disposed) return
        shutdown("radio_error", "Transport Bluetooth fermé.")
        permissionResult?.success(false)
        permissionResult = null
        setState("stopped")
        disposed = true
        methods.setMethodCallHandler(null)
        events.setStreamHandler(null)
        sink = null
    }
}
