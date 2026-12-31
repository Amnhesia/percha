package pe.percha.cobros

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class TurnoTest {
    private val h = Turno.HORA
    private val hoy = 500_000 * h

    @Test fun `sola revisa cada cuatro horas y solo de día`() {
        assertTrue(Turno.toca(hoy, 9, hoy - 4 * h, 0, false)); assertFalse(Turno.toca(hoy, 9, hoy - 3 * h, 0, false))
        for (noche in listOf(22, 23, 0, 3, 6)) assertFalse("$noche", Turno.toca(hoy, noche, 0, 0, false)); for (dia in 7..21) assertTrue("$dia", Turno.toca(hoy, dia, 0, 0, false))
    }

    @Test fun `al abrir la app revisa a cualquier hora, pero no cada vez que se entra y sale`() {
        assertTrue(Turno.toca(hoy, 2, hoy - h, 0, true)); assertFalse(Turno.toca(hoy, 12, hoy - h / 4, 0, true))
    }

    @Test fun `si Shalom puso un freno espera, aunque se abra la app`() {
        assertFalse(Turno.toca(hoy, 12, 0, hoy + 1, true)); assertFalse(Turno.toca(hoy, 12, 0, hoy + 1, false)); assertTrue(Turno.toca(hoy, 12, 0, hoy, false))
    }

    @Test fun `avisa solo de lo que cambió y le importa a la tienda`() {
        val antes = "Pedido 41: En camino\nPedido 42: Llegó a la agencia"
        assertEquals(listOf("Pedido 41: Llegó a la agencia"), Turno.nuevas(antes, listOf("Pedido 41: Llegó a la agencia", "Pedido 42: Llegó a la agencia", "Pedido 43: En camino", "Pedido 44: Shalom no mostró el estado")))
    }

    @Test fun `la hora es la de Lima`() = assertEquals(19, Turno.horaLima(1_798_761_600_000))      // 1 de enero de 2027, 0:00 UTC

    @Test fun `el nombre de un archivo nunca es una ruta`() {
        assertEquals("B001-00000128.pdf", Archivos.nombre("B001-00000128.pdf")); assertEquals("-..-llave", Archivos.nombre("../../llave").takeLast(9)); assertFalse(Archivos.nombre("../x/y").contains('/')); assertEquals("archivo", Archivos.nombre(""))
    }
}
