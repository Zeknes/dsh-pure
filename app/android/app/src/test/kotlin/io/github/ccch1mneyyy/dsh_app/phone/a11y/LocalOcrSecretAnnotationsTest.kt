package io.github.ccch1mneyyy.dsh_app.phone.a11y

import io.github.ccch1mneyyy.dsh_app.phone.VisualBounds
import org.junit.Assert.*
import org.junit.Test

class LocalOcrSecretAnnotationsTest {
    private fun result(label: String, value: String? = null) = LocalOcrResult.Recognized(buildList {
        add(LocalOcrResult.Line(label, 10, 20, 180, 40))
        if (value != null) add(LocalOcrResult.Line(value, 200, 20, 290, 40))
        add(LocalOcrResult.Line("Continue", 200, 200, 290, 230))
    })
    private fun masks(result: LocalOcrResult) = LocalOcrVisual.redactions(result, 300, 240, 300, 240)
    private fun output(result: LocalOcrResult) = LocalOcrVisual.format(result, 300, 240,
        VisualBounds(0, 0, 300, 240), ImageGeometry(0, 0, 1f, 1f, 300, 240)).numbered(1, 7, "sample.app")

}
