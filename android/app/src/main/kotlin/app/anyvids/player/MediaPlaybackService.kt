package app.anyvids.player

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Build
import android.os.IBinder
import android.support.v4.media.MediaMetadataCompat
import android.support.v4.media.session.MediaSessionCompat
import android.support.v4.media.session.PlaybackStateCompat
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import android.content.pm.ServiceInfo
import androidx.media.app.NotificationCompat as MediaNotificationCompat

/**
 * Foreground media-playback service: MediaSession with seekable timeline,
 * artwork, and MediaStyle notification. Playback stays in Flutter/media_kit.
 */
class MediaPlaybackService : Service() {

    private var session: MediaSessionCompat? = null
    private var lastTitle: String = "ANYVIDS"
    private var lastArtist: String = ""
    private var lastPlaying: Boolean = false
    private var lastPosition: Long = 0L
    private var lastDuration: Long = 0L
    private var lastArt: Bitmap? = null
    private var defaultArt: Bitmap? = null

    override fun onCreate() {
        super.onCreate()
        ensureChannel()
        defaultArt = BitmapFactory.decodeResource(resources, R.drawable.ic_media_artwork)
        session = MediaSessionCompat(this, "anyvids").also { s ->
            s.setFlags(
                MediaSessionCompat.FLAG_HANDLES_MEDIA_BUTTONS or
                    MediaSessionCompat.FLAG_HANDLES_TRANSPORT_CONTROLS
            )
            s.setCallback(object : MediaSessionCompat.Callback() {
                override fun onPlay() = emit("play")
                override fun onPause() = emit("pause")
                override fun onSkipToNext() = emit("next")
                override fun onSkipToPrevious() = emit("previous")
                override fun onStop() = emit("stop")
                override fun onSeekTo(pos: Long) {
                    lastPosition = pos.coerceAtLeast(0L)
                    emit("seek", lastPosition)
                    // Optimistic UI update so seek bar does not jump back.
                    publishState()
                }
            })
            s.isActive = true
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                stopForeground(STOP_FOREGROUND_REMOVE)
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_PLAY -> emit("play")
            ACTION_PAUSE -> emit("pause")
            ACTION_NEXT -> emit("next")
            ACTION_PREV -> emit("previous")
            ACTION_UPDATE -> {
                lastTitle = intent.getStringExtra(EXTRA_TITLE) ?: "ANYVIDS"
                lastArtist = intent.getStringExtra(EXTRA_ARTIST) ?: ""
                lastPlaying = intent.getBooleanExtra(EXTRA_PLAYING, false)
                lastPosition = intent.getLongExtra(EXTRA_POSITION, 0L)
                lastDuration = intent.getLongExtra(EXTRA_DURATION, 0L)
                val artPath = intent.getStringExtra(EXTRA_ART_PATH)
                if (!artPath.isNullOrBlank()) {
                    loadArt(artPath)?.let { lastArt = it }
                }
                publishState()
            }
            else -> {
                ServiceCompat.startForeground(
            this,
            NOTIF_ID,
            buildNotification(),
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q)
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
            else 0
        )
            }
        }
        return START_STICKY
    }

    private fun publishState() {
        val s = session ?: return
        val art = lastArt ?: defaultArt
        val meta = MediaMetadataCompat.Builder()
            .putString(MediaMetadataCompat.METADATA_KEY_TITLE, lastTitle)
            .putString(MediaMetadataCompat.METADATA_KEY_ARTIST, lastArtist)
            .putString(MediaMetadataCompat.METADATA_KEY_DISPLAY_TITLE, lastTitle)
            .putString(MediaMetadataCompat.METADATA_KEY_DISPLAY_SUBTITLE, lastArtist)
            .putLong(MediaMetadataCompat.METADATA_KEY_DURATION, lastDuration.coerceAtLeast(0L))
        if (art != null) {
            meta.putBitmap(MediaMetadataCompat.METADATA_KEY_ALBUM_ART, art)
            meta.putBitmap(MediaMetadataCompat.METADATA_KEY_ART, art)
            meta.putBitmap(MediaMetadataCompat.METADATA_KEY_DISPLAY_ICON, art)
        }
        s.setMetadata(meta.build())

        val state = if (lastPlaying) PlaybackStateCompat.STATE_PLAYING
        else PlaybackStateCompat.STATE_PAUSED
        val speed = if (lastPlaying) 1.0f else 0f
        s.setPlaybackState(
            PlaybackStateCompat.Builder()
                .setActions(ACTIONS)
                .setState(state, lastPosition.coerceAtLeast(0L), speed)
                .setBufferedPosition(lastDuration.coerceAtLeast(0L))
                .build()
        )
        ServiceCompat.startForeground(
            this,
            NOTIF_ID,
            buildNotification(),
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q)
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
            else 0
        )
    }

    private fun buildNotification(): Notification {
        val launch = packageManager.getLaunchIntentForPackage(packageName)
        val contentPi = PendingIntent.getActivity(
            this, 0, launch,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val playPause = if (lastPlaying) {
            NotificationCompat.Action(
                android.R.drawable.ic_media_pause, "Pause",
                servicePi(ACTION_PAUSE, 1)
            )
        } else {
            NotificationCompat.Action(
                android.R.drawable.ic_media_play, "Play",
                servicePi(ACTION_PLAY, 2)
            )
        }
        val art = lastArt ?: defaultArt
        val builder = NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle(lastTitle)
            .setContentText(lastArtist)
            .setSmallIcon(android.R.drawable.ic_media_play)
            .setContentIntent(contentPi)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setOnlyAlertOnce(true)
            .setOngoing(lastPlaying)
            .setShowWhen(false)
            .addAction(
                NotificationCompat.Action(
                    android.R.drawable.ic_media_previous, "Prev",
                    servicePi(ACTION_PREV, 3)
                )
            )
            .addAction(playPause)
            .addAction(
                NotificationCompat.Action(
                    android.R.drawable.ic_media_next, "Next",
                    servicePi(ACTION_NEXT, 4)
                )
            )
            .setStyle(
                MediaNotificationCompat.MediaStyle()
                    .setMediaSession(session?.sessionToken)
                    .setShowActionsInCompactView(0, 1, 2)
            )
            .setCategory(NotificationCompat.CATEGORY_TRANSPORT)
            .setPriority(NotificationCompat.PRIORITY_LOW)
        if (art != null) {
            builder.setLargeIcon(art)
        }
        return builder.build()
    }

    private fun loadArt(path: String): Bitmap? {
        return try {
            val opts = BitmapFactory.Options().apply {
                inJustDecodeBounds = true
            }
            BitmapFactory.decodeFile(path, opts)
            var sample = 1
            val max = 512
            while (opts.outWidth / sample > max || opts.outHeight / sample > max) {
                sample *= 2
            }
            val decode = BitmapFactory.Options().apply { inSampleSize = sample }
            BitmapFactory.decodeFile(path, decode)
        } catch (_: Exception) {
            null
        }
    }

    private fun servicePi(action: String, req: Int): PendingIntent {
        val i = Intent(this, MediaPlaybackService::class.java).setAction(action)
        return PendingIntent.getService(
            this, req, i,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    private fun ensureChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val mgr = getSystemService(NotificationManager::class.java) ?: return
        val ch = NotificationChannel(
            CHANNEL_ID,
            "Playback",
            NotificationManager.IMPORTANCE_LOW
        ).apply {
            description = "Media playback controls"
            setShowBadge(false)
        }
        mgr.createNotificationChannel(ch)
    }

    private fun emit(action: String, position: Long? = null) {
        val data = HashMap<String, Any?>()
        data["action"] = action
        if (position != null) data["position"] = position
        MainActivity.emitSessionEvent(data)
    }

    override fun onDestroy() {
        session?.isActive = false
        session?.release()
        session = null
        lastArt = null
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    companion object {
        const val CHANNEL_ID = "anyvids_playback"
        const val NOTIF_ID = 42
        const val ACTION_UPDATE = "app.anyvids.player.UPDATE"
        const val ACTION_STOP = "app.anyvids.player.STOP"
        const val ACTION_PLAY = "app.anyvids.player.PLAY"
        const val ACTION_PAUSE = "app.anyvids.player.PAUSE"
        const val ACTION_NEXT = "app.anyvids.player.NEXT"
        const val ACTION_PREV = "app.anyvids.player.PREV"
        const val EXTRA_TITLE = "title"
        const val EXTRA_ARTIST = "artist"
        const val EXTRA_PLAYING = "playing"
        const val EXTRA_POSITION = "position"
        const val EXTRA_DURATION = "duration"
        const val EXTRA_ART_PATH = "artPath"

        private val ACTIONS =
            (PlaybackStateCompat.ACTION_PLAY or
                PlaybackStateCompat.ACTION_PAUSE or
                PlaybackStateCompat.ACTION_PLAY_PAUSE or
                PlaybackStateCompat.ACTION_SKIP_TO_NEXT or
                PlaybackStateCompat.ACTION_SKIP_TO_PREVIOUS or
                PlaybackStateCompat.ACTION_SEEK_TO or
                PlaybackStateCompat.ACTION_STOP).toLong()
    }
}
