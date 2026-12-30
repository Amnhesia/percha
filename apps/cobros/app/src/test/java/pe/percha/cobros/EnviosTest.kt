package pe.percha.cobros

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class EnviosTest {
    private fun app(titulo: String, texto: String) = Envios.leer("app", titulo, texto)?.texto

    @Test fun `de dónde viene cada aviso`() {
        assertEquals("app", Envios.fuente("pe.com.shalom.overskull")); assertEquals("whatsapp", Envios.fuente("com.whatsapp.w4b")); assertEquals("sms", Envios.fuente("com.otra.sms", "com.otra.sms"))
        assertNull(Envios.fuente("com.otra.sms")); assertNull(Envios.fuente("com.bcp.innovacxion.yapeapp"))
    }

    @Test fun `los avisos de la app de Shalom van con su título`() {
        assertEquals("Tu envío llegó a destino", app("Shalom", "Tu envío  llegó a\ndestino"))
        assertEquals("Envío en destino. Tu orden 12345678 ya está en la agencia", app("Envío en destino", "Tu orden 12345678 ya está en la agencia"))
        assertNull(app("Shalom", "  "))
    }

    @Test fun `la clave de recojo se tapa y las de acceso no salen`() {
        assertEquals("Tu envío 12345678 llegó. Clave de recojo: ****", app("Shalom", "Tu envío 12345678 llegó. Clave de recojo: 4821"))
        assertEquals("Orden 12345678 en destino. CÓDIGO DE SEGURIDAD **** para recoger", app("", "Orden 12345678 en destino. CÓDIGO DE SEGURIDAD 4821 para recoger"))
        for (t in listOf("Tu código de verificación es 445566", "TU CÓDIGO DE VERIFICACIÓN ES 445566", "Cambia tu contraseña", "Tu OTP es 4455", "Nuevo inicio de sesión en tu cuenta")) assertNull(t, app("Shalom", t))
    }

    @Test fun `de los mensajes solo cuentan los de Shalom sobre un envío con número`() {
        val t = "Tu envío 12345678 llegó a la agencia Trujillo"
        assertEquals(t, Envios.leer("whatsapp", "Shalom Empresarial", t)?.texto); assertEquals(t, Envios.leer("sms", "SHALOM", t)?.texto); assertEquals("SHALOM: $t", Envios.leer("sms", "51234", "SHALOM: $t")?.texto)
        assertNull("un amigo", Envios.leer("whatsapp", "Rosa Quispe", "Te mandé por Shalom tu envío, orden 12345678")); assertNull("un amigo por SMS", Envios.leer("sms", "Rosa", "Te mandé por Shalom tu envío, orden 12345678"))
        assertNull("un grupo que se llama así", Envios.leer("whatsapp", "Iglesia Shalom", t, grupo = true)); assertNull("sin número", Envios.leer("whatsapp", "Shalom", "¿A qué hora nos vemos? Llevo el paquete"))
        assertNull("sin hablar de un envío", Envios.leer("whatsapp", "Shalom", "Llámame al 987654321")); assertNull("otra palabra", Envios.leer("sms", "Shalomita", t))
    }

    @Test fun `nada demasiado largo`() = assertEquals(400, app("Shalom", "Tu envío ".repeat(90))!!.length)
}
