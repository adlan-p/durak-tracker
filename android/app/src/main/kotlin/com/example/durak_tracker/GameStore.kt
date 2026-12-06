package com.example.durak_tracker

import android.content.Context
import android.content.SharedPreferences
import org.json.JSONArray
import org.json.JSONObject
import java.util.concurrent.CopyOnWriteArrayList

/** Неизменяемое состояние партии. Формат JSON идентичен Dart-версии (GameState). */
class GameState(
    val deckSize: Int,
    val trump: Int,
    val out: List<Int>,
    val history: List<Int>,
    val version: Long
) {
    val minRank: Int get() = when (deckSize) { 24 -> 9; 36 -> 6; else -> 2 }
    val outSet: Set<Int> by lazy { out.toSet() }

    fun isValid(id: Int): Boolean =
        id >= 0 && id / 20 in 0..3 && id % 20 in minRank..14

    val outCount: Int get() = out.size
    val remaining: Int get() = deckSize - out.size
    val outTrumps: Int get() = out.count { it / 20 == trump }
    val trumpsRemaining: Int get() = deckSize / 4 - outTrumps

    fun toJson(): String = JSONObject()
        .put("deckSize", deckSize)
        .put("trump", trump)
        .put("out", JSONArray(out))
        .put("history", JSONArray(history))
        .put("version", version)
        .toString()
}

/**
 * Единственный источник истины на Android. Flutter и оверлей меняют состояние
 * только через этот объект; все операции сериализованы блокировкой.
 */
object GameStore {
    private const val PREFS = "durak_game"
    private const val KEY = "state"
    private const val MAX_HISTORY = 500

    private val lock = Any()
    private var prefs: SharedPreferences? = null
    private var state: GameState? = null
    private var loaded = false
    private val listeners = CopyOnWriteArrayList<() -> Unit>()

    fun init(ctx: Context) {
        synchronized(lock) {
            if (prefs == null) {
                prefs = ctx.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            }
        }
    }

    fun addListener(l: () -> Unit) { if (!listeners.contains(l)) listeners.add(l) }
    fun removeListener(l: () -> Unit) { listeners.remove(l) }

    private fun ensureLoaded() {
        if (loaded) return
        loaded = true
        val raw = prefs?.getString(KEY, null) ?: return
        state = parse(raw)
        if (state == null) prefs?.edit()?.remove(KEY)?.apply() // повреждённые данные
    }

    fun get(): GameState? = synchronized(lock) { ensureLoaded(); state }
    fun json(): String? = get()?.toJson()

    private fun parse(raw: String): GameState? {
        try {
            val o = JSONObject(raw)
            val deck = o.getInt("deckSize")
            val trump = o.getInt("trump")
            if ((deck != 24 && deck != 36 && deck != 52) || trump !in 0..3) return null
            val base = GameState(deck, trump, emptyList(), emptyList(), 0)
            fun readList(a: JSONArray): List<Int>? {
                val r = ArrayList<Int>()
                for (i in 0 until a.length()) {
                    val id = a.getInt(i)
                    if (!base.isValid(id)) return null
                    r.add(id)
                }
                return r
            }
            val out = readList(o.getJSONArray("out")) ?: return null
            val hist = readList(o.getJSONArray("history")) ?: return null
            if (out.toSet().size != out.size) return null
            return GameState(deck, trump, out, hist, o.optLong("version", 0))
        } catch (e: Exception) {
            return null
        }
    }

    private fun mutate(f: (GameState?) -> GameState?): GameState? {
        var changed = false
        val result = synchronized(lock) {
            ensureLoaded()
            val old = state
            val next = f(old)
            if (next !== old) {
                changed = true
                state = next
                prefs?.edit()?.also { e ->
                    if (next == null) e.remove(KEY) else e.putString(KEY, next.toJson())
                }?.apply()
            }
            next
        }
        if (changed) listeners.forEach { it() }
        return result
    }

    private fun flip(list: List<Int>, id: Int): List<Int> =
        if (list.contains(id)) list.filter { it != id } else list + id

    fun newGame(deck: Int, trump: Int): GameState? = mutate { old ->
        if ((deck != 24 && deck != 36 && deck != 52) || trump !in 0..3) old
        else GameState(deck, trump, emptyList(), emptyList(), (old?.version ?: 0) + 1)
    }

    fun toggle(id: Int): GameState? = mutate { s ->
        if (s == null || !s.isValid(id)) s
        else {
            var h = s.history + id
            if (h.size > MAX_HISTORY) h = h.subList(h.size - MAX_HISTORY, h.size)
            GameState(s.deckSize, s.trump, flip(s.out, id), h, s.version + 1)
        }
    }

    fun undo(): GameState? = mutate { s ->
        if (s == null || s.history.isEmpty()) s
        else {
            val last = s.history.last()
            GameState(s.deckSize, s.trump, flip(s.out, last),
                s.history.subList(0, s.history.size - 1), s.version + 1)
        }
    }

    fun reset(): GameState? = mutate { s ->
        if (s == null) s else GameState(s.deckSize, s.trump, emptyList(), emptyList(), s.version + 1)
    }
}
