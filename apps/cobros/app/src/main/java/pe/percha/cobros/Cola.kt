package pe.percha.cobros

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper

/** Los pagos leídos esperan aquí hasta que el servidor los recibe. Si no hay internet, no se pierden. */
class Cola private constructor(c: Context) : SQLiteOpenHelper(c.applicationContext, "cola", null, 1) {
    data class Fila(val clave: String, val pago: Pago, val fecha: Long, val estado: String, val detalle: String)

    override fun onCreate(db: SQLiteDatabase) = db.execSQL("create table pagos (clave text primary key, app text, monto text, nombre text, codigo text, fecha integer, estado text default 'pendiente', detalle text default '')")
    override fun onUpgrade(db: SQLiteDatabase, a: Int, b: Int) = Unit

    /** false si ese aviso ya estaba. */
    @Synchronized fun guardar(clave: String, p: Pago, fecha: Long): Boolean {
        val v = ContentValues().apply { put("clave", clave); put("app", p.app); put("monto", p.monto); put("nombre", p.nombre); put("codigo", p.codigo); put("fecha", fecha) }
        val nuevo = writableDatabase.insertWithOnConflict("pagos", null, v, SQLiteDatabase.CONFLICT_IGNORE) != -1L
        if (nuevo) writableDatabase.execSQL("delete from pagos where estado <> 'pendiente' and clave not in (select clave from pagos order by fecha desc limit 60)")
        return nuevo
    }

    @Synchronized fun marcar(clave: String, estado: String, detalle: String) { writableDatabase.update("pagos", ContentValues().apply { put("estado", estado); put("detalle", detalle) }, "clave = ?", arrayOf(clave)) }
    @Synchronized fun vaciar() { writableDatabase.delete("pagos", null, null) }
    fun pendientes() = leer("where estado = 'pendiente' order by fecha limit 40")
    fun ultimos() = leer("order by fecha desc limit 40")

    @Synchronized private fun leer(que: String): List<Fila> = readableDatabase.rawQuery("select clave, app, monto, nombre, codigo, fecha, estado, detalle from pagos $que", null).use { c ->
        buildList { while (c.moveToNext()) add(Fila(c.getString(0), Pago(c.getString(1), c.getString(2), c.getString(3), c.getString(4)), c.getLong(5), c.getString(6), c.getString(7))) }
    }

    companion object {
        @Volatile private var una: Cola? = null
        fun de(c: Context) = una ?: synchronized(this) { una ?: Cola(c).also { una = it } }
    }
}
