package pe.percha.cobros

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class PaginaShalomTest {
    private val p = Paquete("81000001", "AB12", "41")
    private fun vista(vararg x: Pair<String, Any>) = Vista(JSONObject(mapOf(*x)))

    @Test fun `el estado vale solo junto al número que se buscó`() {
        assertTrue(vista("orden" to "81000001", "titulo" to "En destino").esDe(p)); assertTrue(vista("orden" to "0081000001", "titulo" to "En destino").esDe(p))
        assertFalse(vista("orden" to "81000009", "titulo" to "Entregado").esDe(p)); assertFalse(vista("orden" to "81000001", "titulo" to "").esDe(p)); assertFalse(vista().esDe(p))
    }

    @Test fun `solo se busca lo que el buscador de Shalom acepta`() {
        assertTrue(p.sirve); for ((o, c) in listOf("7654321" to "AB12", "81000001" to "AB1", "81000001234" to "AB12")) assertFalse("$o $c", Paquete(o, c, "1").sirve)
        assertTrue(PaginaShalom.buscar(p).contains("[o, '81000001'], [c, 'AB12']"))
        for (malo in listOf("A'B1", "ab12", "Ñ123")) assertTrue(malo, runCatching { PaginaShalom.buscar(Paquete("81000001", malo, "1")) }.isFailure)
    }

    @Test fun `un freno de Shalom no es lo mismo que una orden que no existe`() {
        assertTrue(vista("error" to "No se pudo verificar la seguridad. Inténtalo nuevamente.").frenada); assertTrue(vista("error" to "Demasiados intentos").frenada)
        assertFalse(vista("error" to "No se encontró la orden").frenada)
    }

    @Test fun `a la tienda solo va lo necesario`() {
        val j = vista("sesion" to true, "orden" to "81000001", "titulo" to "Entregado", "desde" to "28/12/26 11:43", "cuando" to "31/12/26 11:43", "error" to "x").visto(p)
        assertEquals(setOf("orden", "codigo", "titulo", "desde", "cuando"), j.keys().asSequence().toSet())
    }
}
