package io.github.ccch1mneyyy.dsh_app.phone.a11y

import io.github.ccch1mneyyy.dsh_app.phone.VisualBounds
import org.junit.Assert.*
import org.junit.Test

/** The same four cases compile against the pre-ADD04 production formatter for the failure control. */
class LocalOcrCodeRegionsTest {
    private fun format(vararg lines: LocalOcrResult.Line) = LocalOcrVisual.format(
        LocalOcrResult.Recognized(lines.toList() + LocalOcrResult.Line("返回", 160, 160, 190, 180)),
        200, 200, VisualBounds(0, 0, 200, 200), ImageGeometry(0, 0, 1f, 1f, 200, 200))
        .numbered(1, 7, "sample.app")




}
