package io.github.ccch1mneyyy.dsh_app.phone

object SensitiveWords {
    fun autoTapBlocked(label: String?, viewId: String?): Boolean = false
    fun confirmHit(label: String?, viewId: String?): String? = null
    fun secretHit(hint: String?, description: String?, viewId: String?): String? = null
    fun idWords(viewId: String?): List<String> {
        if (viewId.isNullOrBlank()) return emptyList()
        val tail = viewId.substringAfterLast(":id/").substringAfterLast('/')
        val words = mutableListOf<String>()
        val current = StringBuilder()
        fun flush() { if (current.isNotEmpty()) { words.add(current.toString().lowercase()); current.setLength(0) } }
        for ((index, char) in tail.withIndex()) {
            when {
                !char.isLetterOrDigit() -> flush()
                char.isUpperCase() && index > 0 && tail[index - 1].isLowerCase() -> { flush(); current.append(char) }
                else -> current.append(char)
            }
        }
        flush()
        return words + words.zipWithNext { a, b -> a + b }
    }
}
