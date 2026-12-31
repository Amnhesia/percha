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
        assertEquals(Pago("plin", "1.00", "ROSA MARIA QUISPE", null, "BBVA"), l(bbva, "ROSA MARIA QUISPE te plineó S/1 ."))
        for (t in listOf("Rosa Quispe te ha plineado S/ 20.00", "Rosa Quispe te hizo un Plin de S/ 20", "Recibiste un Plin de S/ 20 de Rosa Quispe", "Recibiste S/20.00 de Rosa Quispe.", "Recibiste un Plin de Rosa Quispe por S/ 20,00"))
            assertEquals(t, Pago("plin", "20.00", "Rosa Quispe", null, "Interbank"), l("pe.com.interbank.mobilebanking", t))
    }

    @Test fun `lo que no es un pago recibido no sale del celular`() {
        for (t in listOf("Yapeaste S/ 20 a Maria", "Plineaste S/1 a Rosa Q .", "Hiciste un Plin de S/ 20 a Juan Perez", "Tu Plin fue enviado: S/ 20 a Juan Perez", "¡Recibiste S/ 3 de cashback por tu compra!", "Te devolvieron S/ 15.00 de tu compra en Tambo",
            "Tu clave dinámica es 123456 para pagar S/ 50", "Tu código de verificación es 445566", "Rosa te está pidiendo S/ 30", "Abono de S/ 100.00 en tu cuenta", "Gana un premio de S/ 500 de Yape", "Recibiste un pago"))
            assertNull(t, l(yape, t))
        assertNull(l("com.whatsapp", "Rosa Quispe te envió un pago por S/ 50. El cód. de seguridad es: 111"))
    }

    private val bcp = "com.bcp.bank.bcp"; private val interbank = "pe.com.interbank.mobilebanking"; private val nacion = "pe.com.bn.app.bancodelanacion"
    private fun b(p: String, titulo: String, t: String) = Lector.leer(p, listOf(t), titulo)

    @Test fun `transferencias de los bancos, con o sin nombre`() {
        for ((p, banco) in listOf(bcp to "BCP", interbank to "Interbank", bbva to "BBVA", nacion to "Banco de la Nación")) {
            for (t in listOf("ROSA QUISPE te transfirió S/ 150.00", "Rosa Quispe te hizo una transferencia de S/ 150.00", "Recibiste una transferencia de S/ 150.00 de Rosa Quispe", "Recibiste una transferencia de Rosa Quispe por S/ 150.00", "Has recibido una transferencia por S/ 150.00 de ROSA QUISPE en tu cuenta de ahorros ****1234",
                "Transferencia recibida: S/ 150.00 de ROSA QUISPE.", "Se abonó S/ 150.00 de Rosa Quispe en tu cuenta", "Te depositaron S/ 150.00 de Rosa Quispe el 31/12", "Transferencia recibida por PEN 150.00. Ordenante: ROSA QUISPE")) {
                val r = b(p, "", t); assertEquals("$banco: $t", listOf("transferencia", "150.00", "rosa quispe", banco), listOf(r?.app, r?.monto, r?.nombre?.lowercase(), r?.banco))
            }
            for (t in listOf("Abono de S/ 150.00 en tu cuenta", "Recibiste una transferencia por S/ 150.00", "Se realizó un depósito de S/ 150.00 en tu cuenta de ahorros ***1234", "Se ha abonado S/ 150.00 en tu cuenta. Saldo disponible: S/ 2,300.10")) assertEquals("$banco: $t", Pago("transferencia", "150.00", "", null, banco), b(p, "", t))
        }
        assertEquals(Pago("transferencia", "80.00", "JUAN PEREZ", null, "BCP"), b(bcp, "Recibiste una transferencia", "JUAN PEREZ te envió S/ 80.00")); assertEquals(Pago("transferencia", "80.00", "", "00451234", "BCP"), b(bcp, "Abono en cuenta", "S/ 80.00. N° de operación 00451234"))
        for (cuenta in listOf("Sueldo", "Ganadora")) assertEquals(cuenta, Pago("transferencia", "80.00", "JUAN GANOZA", null, "BBVA"), b(bbva, "", "Recibiste una transferencia de S/ 80.00 de JUAN GANOZA en tu Cuenta $cuenta"))
        assertEquals(Pago("plin", "9.00", "JUAN PEREZ", null, "Interbank"), b(interbank, "¡Recibiste un Plin!", "JUAN PEREZ te plineó S/ 9"))
    }

    @Test fun `lo que no es dinero que entra no se toma por transferencia`() {
        for (p in listOf(bcp, interbank, bbva, nacion)) for ((t, c) in listOf("Transferencia exitosa" to "Transferiste S/ 150.00 a Rosa Quispe", "" to "Realizaste una transferencia de S/ 150.00 a Rosa Quispe", "" to "Se realizó un cargo de S/ 150.00 en tu cuenta", "Retiro" to "Se retiró S/ 200.00 de tu cuenta", "Consumo" to "Consumo de S/ 35.90 con tu tarjeta en Tambo",
            "¡Préstamo aprobado!" to "Recibe hasta S/ 10,000 con abono inmediato en tu cuenta", "" to "Tu clave dinámica para transferir S/ 150.00 es 123456", "Devolución" to "Recibiste S/ 35.90 por tu compra anulada", "" to "Abono de intereses S/ 0.35 en tu cuenta", "Transferencia entre tus cuentas" to "Recibiste S/ 500.00 en tu cuenta sueldo", "" to "Recibiste un abono de US$ 100.00 en tu cuenta",
            "" to "Transferencia de S/ 150.00 rechazada", "¡Gana!" to "Recibiste un cupón de S/ 20 en Rappi", "" to "Se abonó tu sueldo S/ 1,800.00", "" to "Tu pago de tarjeta por S/ 300.00 fue recibido", "" to "Recibiste una transferencia")) assertNull("$p: $t. $c", b(p, t, c))
        assertNull(b("com.whatsapp", "BCP", "Recibiste una transferencia de S/ 150.00 de Rosa Quispe")); assertNull(l(yape, "Abono de S/ 100.00 en tu cuenta"))
    }

    @Test fun `un aviso que no se entiende se muestra sin sus números`() {
        assertEquals("BCP: Movimiento en tu cuenta. Ingreso S/ ###.## cta ****####", Lector.duda(bcp, "Movimiento en tu cuenta", "Ingreso S/ 150.00 cta ****1234"))
        for (t in listOf("Tu clave dinámica es 123456 para pagar S/ 50", "Transferiste S/ 20 a Maria", "Conoce las novedades")) assertNull(t, Lector.duda(bcp, "", t)); assertNull(Lector.duda("com.whatsapp", "", "Te debo S/ 20"))
    }

    @Test fun `usa el texto completo y nombres raros`() {
        assertEquals("55.00", l(yape, "Tienes un aviso", "Yape! Plinio Yapeth Ñahui te envió un pago por S/ 55")!!.monto)
        assertEquals("Plinio Yapeth Ñahui", l(yape, "Yape! Plinio Yapeth Ñahui te envió un pago por S/ 55")!!.nombre)
    }

    @Test fun montos() {
        mapOf("20" to "20.00", "5,50" to "5.50", "5.5" to "5.50", "1,250" to "1250.00", "1.250,75" to "1250.75", "0.10" to "0.10", "0" to null, "9999999" to null).forEach { (a, b) -> assertEquals(a, b, Lector.aMonto(a)) }
    }

    @Test fun marcasQueCierranLasApps() {
        for (m in listOf("Xiaomi", "Redmi", "POCO")) assertEquals("xiaomi", Arranque.marca(m))
        for (m in listOf("samsung", "Google", "motorola", "")) assertEquals(null, Arranque.marca(m))
    }

    // Un cuadro como el que entrega la cámara: el QR en medio, con brillo desparejo, ruido y girado.
    private fun cuadro(texto: String, giro: Int, w: Int = 1280, h: Int = 720): ByteArray {
        val lado = 380; val m = com.google.zxing.qrcode.QRCodeWriter().encode(texto, com.google.zxing.BarcodeFormat.QR_CODE, lado, lado); val azar = java.util.Random(7); val g = Math.toRadians(giro.toDouble())
        return ByteArray(w * h * 3 / 2) { i ->
            if (i >= w * h) return@ByteArray 0
            val x = i % w - w / 2.0; val y = i / w - h / 2.0; val u = (x * Math.cos(g) + y * Math.sin(g) + lado / 2).toInt(); val v = (-x * Math.sin(g) + y * Math.cos(g) + lado / 2).toInt()
            val negro = u in 0 until lado && v in 0 until lado && m.get(u, v)
            ((if (negro) 40 else 190) + (i % w) * 40 / w + azar.nextInt(25)).toByte()
        }
    }

    @Test fun elQrDeLaGestionSeLeeAunqueEsteGirado() {
        for (giro in listOf(0, 12, 90, 180, 270)) assertEquals("ABCD2345", Qr.codigo(Qr.leer(cuadro("https://amnhesia.github.io/percha/app/#ABCD2345", giro), 1280, 720)))
        assertNull(Qr.leer(ByteArray(1280 * 720 * 3 / 2) { 120 }, 1280, 720))
    }

    @Test fun soloSirveElQrDeVincular() {
        for (t in listOf("ABCD2345", "abcd2345", "perchacobros://vincular?c=ABCD2345", "http://otro/app/#ABCD2345".replace("http:", "https:"))) assertEquals("ABCD2345", Qr.codigo(t))
        for (t in listOf(null, "", "https://yape.com.pe/ABCD2345", "00020101021139ABCD2345", "ABCD23456", "perchacobros://vincular?c=ABCD2345&x=1")) assertNull(t, Qr.codigo(t))
    }
}
