package io.github.ccch1mneyyy.dsh_app.phone.a11y

import io.github.ccch1mneyyy.dsh_app.phone.VisualBounds
import org.junit.Assert.*
import org.junit.Test

/** ADD05: every recognized secret label needs its own covered value before an image is retained. */
class LocalOcrSecretValuesTest {
    private fun line(text: String, left: Int, top: Int, right: Int, bottom: Int) =
        LocalOcrResult.Line(text, left, top, right, bottom)
    private fun recognized(vararg lines: LocalOcrResult.Line) = LocalOcrResult.Recognized(
        lines.toList() + line("Continue", 220, 200, 295, 230))
    private fun masks(result: LocalOcrResult) = LocalOcrVisual.redactions(result, 300, 240, 300, 240)
    private fun output(result: LocalOcrResult) = LocalOcrVisual.format(result, 300, 240,
        VisualBounds(0, 0, 300, 240), ImageGeometry(0, 0, 1f, 1f, 300, 240)).numbered(1, 7, "sample.app")



}
