package app.anyvids.player

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.os.Build
import android.os.IBinder
import android.support.v4.media.MediaMetadataCompat
import android.support.v4.media.session.MediaSessionCompat
import android.support.v4.media.session.PlaybackStateCompat
import androidx.core.app.NotificationCompat
import androidx.media.app.NotificationCompat as MediaNotificationCompat

/**
 * Foreground media-playback service driving a MediaSession + notification.
 * Playback itself stays in Flutter/media_kit; this service only surfaces
 * system controls and keeps the process eligible under Android 14+ rules.
 */
class MediaPlaybackService : Service() {

    private var session: MediaSessionCompat? = null

    override fun onCreate() {
        super.onCreate()
        ensureChannel()
        session = MediaSessionCompat(this, "anyvids").also { s ->
            s.setCallback(object : MediaSessionCompat.Callback() {
                override fun onPlay() = emit("play")
                override fun onPause() = emit("pause")
                override fun onSkipToNext() = emit("next")
                override fun onSkipToPrevious() = emit("previous")
                override fun onStop() = emit("stop")
                override fun onSeekTo(pos: Long) = emit("seek", pos)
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
                val title = intent.getStringExtra(EXTRA_TITLE) ?: "ANYVIDS"
                val artist = intent.getStringExtra(EXTRA_ARTIST) ?: ""
                val playing = intent.getBooleanExtra(EXTRA_PLAYING, false)
                val position = intent.getLongExtra(EXTRA_POSITION, 0L)
                val duration = intent.getLongExtra(EXTRA_DURATION, 0L)
                applyState(title, artist, playing, position, duration)
            }
            else -> {
                // Start in foreground immediately with idle notification.
                startForeground(NOTIF_ID, buildNotification("ANYVIDS", "", false))
            }
        }
        return START_STICKY
    }

    private fun applyState(
        title: String,
        artist: String,
        playing: Boolean,
        position: Long,
        duration: Long,
    ) {
        val s = session ?: return
        s.setMetadata(
            MediaMetadataCompat.Builder()
                .putString(MediaMetadataCompat.METADATA_KEY_TITLE, title)
                .putString(MediaMetadataCompat.METADATA_KEY_ARTIST, artist)
                .putLong(MediaMetadataCompat.METADATA_KEY_DURATION, duration)
                .build()
        )
        val state = if (playing) PlaybackStateCompat.STATE_PLAYING
        else PlaybackStateCompat.STATE_PAUSED
        s.setPlaybackState(
            PlaybackStateCompat.Builder()
                .setActions(
                    PlaybackStateCompat.ACTION_PLAY or
                        PlaybackStateCompat.ACTION_PAUSE or
                        PlaybackStateCompat.ACTION_PLAY_PAUSE or
                        PlaybackStateCompat.ACTION_SKIP_TO_NEXT or
                        PlaybackStateCompat.ACTION_SKIP_TO_PREVIOUS or
                        PlaybackStateCompat.ACTION_SEEK_TO or
                        PlaybackStateCompat.ACTION_STOP
                )
                .setState(state, position, if (playing) 1.0f else 0f)
                .build()
        )
        startForeground(NOTIF_ID, buildNotification(title, artist, playing))
    }

    private fun buildNotification(title: String, artist: String, playing: Boolean): Notification {
        val launch = packageManager.getLaunchIntentForPackage(packageName)
        val contentPi = PendingIntent.getActivity(
            this, 0, launch,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val playPauseAction = if (playing) {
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
        val builder = NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle(title)
            .setContentText(artist)
            .setSmallIcon(android.R.drawable.ic_media_play)
            .setContentIntent(contentPi)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setOnlyAlertOnce(true)
            .setOngoing(playing)
            .addAction(
                NotificationCompat.Action(
                    android.R.drawable.ic_media_previous, "Prev",
                    servicePi(ACTION_PREV, 3)
                )
            )
            .addAction(playPauseAction)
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
        return builder.build()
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
    }
}
