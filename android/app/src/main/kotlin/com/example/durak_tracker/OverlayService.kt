package com.example.durak_tracker

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/** Ограничивает высоту ScrollView, чтобы панель оставалась компактной. */
private class MaxHeightScrollView(ctx: Context, private val maxH: Int) : ScrollView(ctx) {
    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        super.onMeasure(widthMeasureSpec,
            View.MeasureSpec.makeMeasureSpec(maxH, View.MeasureSpec.AT_MOST))
    }
}

class OverlayService : Service() {

    companion object {
        @Volatile var running = false
        const val ACTION_STOP = "com.example.durak_tracker.STOP_OVERLAY"
        private const val CHANNEL = "overlay"
        private const val NOTIF_ID = 1001
        private const val PREFS = "overlay_prefs"
        private val SUITS = arrayOf("♠", "♥", "♦", "♣")
    }

    private lateinit var wm: WindowManager
    private lateinit var prefs: SharedPreferences
    private val handler = Handler(Looper.getMainLooper())

    private var bubble: View? = null
    private var panel: View? = null
    private var panelW = 0
    private var countersView: TextView? = null
    private var undoView: TextView? = null
    private var gridHolder: LinearLayout? = null
    private val cells = HashMap<Int, TextView>()
    private var builtDeck = -1
    private var setupMode = false
    private var selDeck = 0
    private var selTrump = -1

    private val listener: () -> Unit = { handler.post { refresh() } }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        GameStore.init(applicationContext)
        wm = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        prefs = getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        running = true
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        startAsForeground() // обязательно сразу после startForegroundService
        if (intent?.action == ACTION_STOP) {
            stopSelf()
            return START_NOT_STICKY
        }
        if (!Settings.canDrawOverlays(this)) {
            stopSelf()
            return START_NOT_STICKY
        }
        // Повторный запуск не создаёт вторую кнопку.
        if (bubble == null) {
            try {
                addBubble()
                GameStore.addListener(listener)
            } catch (e: Exception) {
                stopSelf()
                return START_NOT_STICKY
            }
        }
        return START_STICKY
    }

    override fun onDestroy() {
        running = false
        GameStore.removeListener(listener)
        hidePanel()
        bubble?.let { try { wm.removeView(it) } catch (e: Exception) { } }
        bubble = null
        super.onDestroy()
    }

    // ---------- уведомление foreground service ----------

    private fun startAsForeground() {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL, "Плавающая кнопка", NotificationManager.IMPORTANCE_LOW))
        }
        val imm = if (Build.VERSION.SDK_INT >= 23) PendingIntent.FLAG_IMMUTABLE else 0
        val launch = packageManager.getLaunchIntentForPackage(packageName) ?: Intent()
        val open = PendingIntent.getActivity(this, 0, launch, imm or PendingIntent.FLAG_UPDATE_CURRENT)
        val stop = PendingIntent.getService(this, 1,
            Intent(this, OverlayService::class.java).setAction(ACTION_STOP),
            imm or PendingIntent.FLAG_UPDATE_CURRENT)
        val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, CHANNEL)
        else Notification.Builder(this)
        @Suppress("DEPRECATION")
        val n = b.setContentTitle("Дурак — Трекер карт")
            .setContentText("Плавающая кнопка включена")
            .setSmallIcon(applicationInfo.icon)
            .setContentIntent(open)
            .setOngoing(true)
            .addAction(0, "Остановить", stop)
            .build()
        if (Build.VERSION.SDK_INT >= 34) startForeground(NOTIF_ID, n, 0x40000000) // SPECIAL_USE
        else startForeground(NOTIF_ID, n)
    }

    // ---------- утилиты ----------

    private fun dp(v: Int): Int = (v * resources.displayMetrics.density + 0.5f).toInt()
    private fun c(v: Long): Int = v.toInt()

    private fun overlayType(): Int =
        if (Build.VERSION.SDK_INT >= 26) WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        else @Suppress("DEPRECATION") WindowManager.LayoutParams.TYPE_PHONE

    private fun rounded(fill: Int, radius: Int, stroke: Int? = null) = GradientDrawable().apply {
        setColor(fill)
        cornerRadius = radius.toFloat()
        if (stroke != null) setStroke(dp(1), stroke)
    }

    private fun clamp(lp: WindowManager.LayoutParams, v: View) {
        val dm = resources.displayMetrics
        val w = if (v.width > 0) v.width else max(lp.width, 0)
        val h = if (v.height > 0) v.height else max(lp.height, 0)
        lp.x = lp.x.coerceIn(0, max(0, dm.widthPixels - w))
        lp.y = lp.y.coerceIn(0, max(0, dm.heightPixels - h))
    }

    /** Перетаскивание окна за handle; короткое касание = onTap. */
    private fun attachDrag(
        handle: View, moving: View, lp: WindowManager.LayoutParams,
        onTap: (() -> Unit)?, onMoved: () -> Unit
    ) {
        var sx = 0; var sy = 0; var tx = 0f; var ty = 0f; var moved = false
        handle.setOnTouchListener { _, e ->
            when (e.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    sx = lp.x; sy = lp.y; tx = e.rawX; ty = e.rawY; moved = false
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = (e.rawX - tx).toInt()
                    val dy = (e.rawY - ty).toInt()
                    if (!moved && (abs(dx) > dp(6) || abs(dy) > dp(6))) moved = true
                    if (moved) {
                        lp.x = sx + dx; lp.y = sy + dy
                        clamp(lp, moving)
                        try { wm.updateViewLayout(moving, lp) } catch (ex: Exception) { }
                    }
                }
                MotionEvent.ACTION_UP -> if (moved) onMoved() else onTap?.invoke()
            }
            true
        }
    }

    // ---------- плавающая кнопка ----------

    private fun addBubble() {
        val size = dp(52)
        val dm = resources.displayMetrics
        val tv = TextView(this).apply {
            text = "♠♥"
            gravity = Gravity.CENTER
            textSize = 16f
            setTypeface(null, Typeface.BOLD)
            setTextColor(Color.WHITE)
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(c(0xE62E7D32))
                setStroke(dp(2), Color.WHITE)
            }
            contentDescription = "Трекер карт"
        }
        val lp = WindowManager.LayoutParams(
            size, size, overlayType(),
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = prefs.getInt("bx", dm.widthPixels - size - dp(8))
            y = prefs.getInt("by", dm.heightPixels / 3)
        }
        clamp(lp, tv)
        attachDrag(tv, tv, lp, { togglePanel() }) {
            prefs.edit().putInt("bx", lp.x).putInt("by", lp.y).apply()
        }
        wm.addView(tv, lp)
        bubble = tv
    }

    private fun togglePanel() { if (panel != null) hidePanel() else showPanel() }

    // ---------- панель с колодой ----------

    private fun smallButton(label: String): TextView = TextView(this).apply {
        text = label
        textSize = 18f
        gravity = Gravity.CENTER
        setTextColor(c(0xFF212121))
        background = rounded(c(0xFFE0E0E0), dp(8))
    }

    private fun showPanel() {
        if (panel != null) return
        val dm = resources.displayMetrics
        panelW = min(dm.widthPixels - dp(12), dp(440))

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            background = rounded(c(0xF2FAFAFA), dp(12), c(0xFF9E9E9E))
            setPadding(dp(4), dp(2), dp(4), dp(4))
        }
        val header = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        val counters = TextView(this).apply {
            textSize = 12f
            setTypeface(null, Typeface.BOLD)
            setTextColor(c(0xFF212121))
            setPadding(dp(6), dp(6), dp(6), dp(6))
        }
        header.addView(counters, LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f))
        val undo = smallButton("↶").apply { setOnClickListener { GameStore.undo() } }
        val close = smallButton("✕").apply { setOnClickListener { hidePanel() } }
        val newGame = smallButton("Новая\nпартия").apply {
            textSize = 10f
            includeFontPadding = false
            setOnClickListener { if (setupMode) closeSetup() else openSetup() }
        }
        val bl = { LinearLayout.LayoutParams(dp(40), dp(36)).apply { setMargins(dp(2), 0, dp(2), 0) } }
        header.addView(undo, bl())
        header.addView(newGame, LinearLayout.LayoutParams(dp(60), dp(36)).apply { setMargins(dp(2), 0, dp(2), 0) })
        header.addView(close, bl())
        root.addView(header)

        val holder = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        val scroll = MaxHeightScrollView(this, (dm.heightPixels * 0.6).toInt()).apply { addView(holder) }
        root.addView(scroll)

        val lp = WindowManager.LayoutParams(
            panelW, ViewGroup.LayoutParams.WRAP_CONTENT, overlayType(),
            // Не берём фокус и пропускаем касания вне панели — игра остаётся доступной.
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = prefs.getInt("px", (dm.widthPixels - panelW) / 2)
            y = prefs.getInt("py", dp(120))
        }
        attachDrag(counters, root, lp, null) {
            prefs.edit().putInt("px", lp.x).putInt("py", lp.y).apply()
        }

        countersView = counters
        undoView = undo
        gridHolder = holder
        builtDeck = -1
        setupMode = false
        cells.clear()
        panel = root
        wm.addView(root, lp)
        refresh()
        root.post {
            clamp(lp, root)
            try { wm.updateViewLayout(root, lp) } catch (e: Exception) { }
        }
    }

    private fun hidePanel() {
        panel?.let { try { wm.removeView(it) } catch (e: Exception) { } }
        panel = null
        countersView = null
        undoView = null
        gridHolder = null
        cells.clear()
        builtDeck = -1
        setupMode = false
    }

    private fun rankLabel(r: Int) = when (r) { 11 -> "В"; 12 -> "Д"; 13 -> "К"; 14 -> "Т"; else -> "$r" }

    private fun buildGrid(holder: LinearLayout, s: GameState) {
        holder.removeAllViews()
        cells.clear()
        val cols = s.deckSize / 4
        val cellW = min((panelW - dp(8)) / cols - dp(2), dp(48))
        for (suit in 0..3) {
            val row = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
            for (rank in s.minRank..14) {
                val id = suit * 20 + rank
                val tv = TextView(this).apply {
                    text = "${rankLabel(rank)}\n${SUITS[suit]}"
                    gravity = Gravity.CENTER
                    textSize = if (cols > 9) 11f else 13f
                    includeFontPadding = false
                    setPadding(0, 0, 0, 0)
                    setTypeface(null, Typeface.BOLD)
                    setOnClickListener { GameStore.toggle(id) }
                }
                val lp = LinearLayout.LayoutParams(cellW, dp(42)).apply {
                    setMargins(dp(1), dp(1), dp(1), dp(1))
                }
                row.addView(tv, lp)
                cells[id] = tv
            }
            holder.addView(row)
        }
        builtDeck = s.deckSize
    }

    private fun styleCell(tv: TextView, id: Int, s: GameState) {
        val out = s.outSet.contains(id)
        val suit = id / 20
        val trump = suit == s.trump
        val fill = if (out) c(0xFFBDBDBD) else if (trump) c(0xFFFFE9A0) else Color.WHITE
        val stroke = if (out) c(0xFF9E9E9E) else if (trump) c(0xFFC9A227) else c(0xFFB0B0B0)
        tv.background = rounded(fill, dp(5), stroke)
        tv.setTextColor(
            if (out) c(0xFF757575) else if (suit == 1 || suit == 2) c(0xFFD32F2F) else c(0xFF212121))
        tv.paintFlags = if (out) tv.paintFlags or Paint.STRIKE_THRU_TEXT_FLAG
        else tv.paintFlags and Paint.STRIKE_THRU_TEXT_FLAG.inv()
    }

    private fun optionButton(label: String, color: Int, size: Float): TextView = TextView(this).apply {
        text = label
        textSize = size
        gravity = Gravity.CENTER
        setTypeface(null, Typeface.BOLD)
        setTextColor(color)
    }

    private fun styleOption(tv: TextView, selected: Boolean) {
        tv.background = GradientDrawable().apply {
            cornerRadius = dp(8).toFloat()
            setColor(if (selected) c(0xFFFFE9A0) else Color.WHITE)
            setStroke(if (selected) dp(3) else dp(1), if (selected) c(0xFFC9A227) else c(0xFFB0B0B0))
        }
    }

    private fun closeSetup() {
        setupMode = false
        builtDeck = -1
        refresh()
    }

    /** Экран выбора колоды и козыря внутри панели. Выбор каждый раз пустой. */
    private fun openSetup() {
        val holder = gridHolder ?: return
        setupMode = true
        selDeck = 0
        selTrump = -1
        holder.removeAllViews()
        cells.clear()
        builtDeck = -1
        countersView?.text = "Новая партия"

        val dark = c(0xFF212121)
        val red = c(0xFFD32F2F)
        val box = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(6), dp(4), dp(6), dp(6))
        }
        fun title(t: String) = TextView(this).apply {
            text = t
            textSize = 13f
            setTypeface(null, Typeface.BOLD)
            setTextColor(dark)
            setPadding(0, dp(6), 0, dp(4))
        }
        val rowLp = { LinearLayout.LayoutParams(0, dp(48), 1f).apply { setMargins(dp(3), 0, dp(3), 0) } }

        box.addView(title("Размер колоды"))
        val deckRow = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
        val decks = listOf(24, 36, 52)
        val deckViews = decks.map { d ->
            optionButton(if (d == 36) "36 карт" else "$d карты", dark, 15f).also { deckRow.addView(it, rowLp()) }
        }
        box.addView(deckRow)

        box.addView(title("Козырная масть"))
        val trumpRow = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
        val trumpViews = (0..3).map { t ->
            optionButton(SUITS[t], if (t == 1 || t == 2) red else dark, 26f)
                .also { trumpRow.addView(it, rowLp()) }
        }
        box.addView(trumpRow)

        if (GameStore.get() != null) {
            box.addView(TextView(this).apply {
                text = "Текущие отметки и история будут сброшены"
                textSize = 11f
                setTextColor(c(0xFF757575))
                setPadding(0, dp(8), 0, 0)
            })
        }

        val actions = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
        val cancel = optionButton("Отмена", dark, 15f)
        cancel.background = rounded(c(0xFFE0E0E0), dp(8))
        val start = optionButton("Начать игру", Color.WHITE, 15f)
        actions.addView(cancel, rowLp())
        actions.addView(start, rowLp())
        box.addView(actions, LinearLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT
        ).apply { topMargin = dp(10) })

        fun restyle() {
            deckViews.forEachIndexed { i, v -> styleOption(v, selDeck == decks[i]) }
            trumpViews.forEachIndexed { i, v -> styleOption(v, selTrump == i) }
            val ready = selDeck != 0 && selTrump >= 0
            start.background = rounded(if (ready) c(0xFF2E7D32) else c(0xFF9E9E9E), dp(8))
            start.alpha = if (ready) 1f else 0.6f
        }
        deckViews.forEachIndexed { i, v -> v.setOnClickListener { selDeck = decks[i]; restyle() } }
        trumpViews.forEachIndexed { i, v -> v.setOnClickListener { selTrump = i; restyle() } }
        cancel.setOnClickListener { closeSetup() }
        start.setOnClickListener {
            if (selDeck != 0 && selTrump >= 0) {
                setupMode = false
                builtDeck = -1
                GameStore.newGame(selDeck, selTrump)
                refresh()
            }
        }
        restyle()
        holder.addView(box)
    }

    private fun refresh() {
        val holder = gridHolder ?: return
        val cv = countersView ?: return
        if (setupMode) {
            cv.text = "Новая партия"
            return
        }
        val s = GameStore.get()
        if (s == null) {
            cv.text = "Нет активной партии"
            undoView?.alpha = 0.35f
            if (builtDeck != 0) {
                holder.removeAllViews()
                cells.clear()
                holder.addView(TextView(this).apply {
                    text = "Откройте приложение и начните партию"
                    setPadding(dp(8), dp(8), dp(8), dp(12))
                    setTextColor(c(0xFF424242))
                })
                builtDeck = 0
            }
            return
        }
        if (builtDeck != s.deckSize) buildGrid(holder, s)
        for ((id, tv) in cells) styleCell(tv, id, s)
        cv.text = "Вышло ${s.outCount} · Осталось ${s.remaining} · Козыри ${SUITS[s.trump]} ${s.trumpsRemaining}"
        undoView?.alpha = if (s.history.isEmpty()) 0.35f else 1f
    }
}
