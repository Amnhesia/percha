package pe.percha.cobros

import android.os.Build
import android.view.View
import android.view.WindowInsets

/** Deja libre lo que ocupan la barra de estado, la de navegación, el teclado y la cámara. */
fun View.dentroDeLaPantalla() = setOnApplyWindowInsetsListener { v, i ->
    if (Build.VERSION.SDK_INT >= 30) { val s = i.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.ime() or WindowInsets.Type.displayCutout()); v.setPadding(s.left, s.top, s.right, s.bottom) }
    else @Suppress("DEPRECATION") v.setPadding(i.systemWindowInsetLeft, i.systemWindowInsetTop, i.systemWindowInsetRight, i.systemWindowInsetBottom)
    i
}
