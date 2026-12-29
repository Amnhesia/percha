package pe.percha.cobros

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class LectorTest {
    private val yape = "com.bcp.innovacxion.yapeapp"
    private val bbva = "com.bbva.nxt_peru"
    private fun l(p: String, vararg t: String) = Lector.leer(p, t.toList())

    @Test fun `avisos reales de Yape`() {
        assertEquals(Pago("yape", "1.00", "Lidia Cas*", "296"), l(yape, "Lidia Cas* te envió un pago por S/ 1. El cód. de seguridad es: 296"))
        assertEquals(Pago("yape", "1.00", "ANA MAMANI", null), l(yape, "Yape! ANA MAMANI te envió un pago por S/ 1"))
        assertEquals(Pago("yape", "1250.50", "Rosa Qui*", "007"), l(yape, "Confirmación de Pago: Yape! Rosa Qui* te envió un pago por S/ 1,250.50. El cód. de seguridad es: 007"))
    }

    @Test fun `en mayúsculas también`() = assertEquals(Pago("yape", "10.00", "ROSA", null), l(yape, "YAPE! ROSA TE ENVIÓ UN PAGO POR S/ 10"))

    @Test fun `avisos de Plin`() {
        assertEquals(Pago("plin", "1.00", "ROSA MARIA QUISPE", null), l(bbva, "ROSA MARIA QUISPE te plineó S/1 ."))
        for (t in listOf("Rosa Quispe te ha plineado S/ 20.00", "Rosa Quispe te hizo un Plin de S/ 20", "Recibiste un Plin de S/ 20 de Rosa Quispe", "Recibiste S/20.00 de Rosa Quispe.", "Recibiste un Plin de Rosa Quispe por S/ 20,00"))
            assertEquals(t, Pago("plin", "20.00", "Rosa Quispe", null), l("pe.com.interbank.mobilebanking", t))
    }

    @Test fun `lo que no es un pago recibido no sale del celular`() {
        for (t in listOf("Yapeaste S/ 20 a Maria", "Plineaste S/1 a Rosa Q .", "Hiciste un Plin de S/ 20 a Juan Perez", "Tu Plin fue enviado: S/ 20 a Juan Perez", "¡Recibiste S/ 3 de cashback por tu compra!", "Te devolvieron S/ 15.00 de tu compra en Tambo",
            "Tu clave dinámica es 123456 para pagar S/ 50", "Tu código de verificación es 445566", "Rosa te está pidiendo S/ 30", "Abono de S/ 100.00 en tu cuenta", "Gana un premio de S/ 500 de Yape", "Recibiste un pago"))
            assertNull(t, l(yape, t))
        assertNull(l("com.whatsapp", "Rosa Quispe te envió un pago por S/ 50. El cód. de seguridad es: 111"))
    }

    @Test fun `usa el texto completo y nombres raros`() {
        assertEquals("55.00", l(yape, "Tienes un aviso", "Yape! Plinio Yapeth Ñahui te envió un pago por S/ 55")!!.monto)
        assertEquals("Plinio Yapeth Ñahui", l(yape, "Yape! Plinio Yapeth Ñahui te envió un pago por S/ 55")!!.nombre)
    }

    @Test fun montos() {
        mapOf("20" to "20.00", "5,50" to "5.50", "5.5" to "5.50", "1,250" to "1250.00", "1.250,75" to "1250.75", "0.10" to "0.10", "0" to null, "9999999" to null).forEach { (a, b) -> assertEquals(a, b, Lector.aMonto(a)) }
    }
}
