package dev.abhranilpaul.intent

/** Pure policy shared by the service and JVM boundary tests. Deadlines are monotonic. */
data class FocusPolicy(
    val revision: Long,
    val enabled: Boolean,
    val sessionId: String,
    val title: String,
    val bootId: String,
    val deadline: Long,
    val packages: Set<String>,
    val grants: Map<String, Long>,
) {
    fun active(now: Long, boot: String): Boolean =
        enabled && bootId == boot && now >= 0 && now < deadline && packages.isNotEmpty()

    fun blocks(pkg: String, now: Long, boot: String, essential: Set<String>): Boolean =
        active(now, boot) && pkg in packages && pkg !in essential &&
            !alwaysEssential(pkg) && now >= (grants[pkg] ?: 0L)

    companion object {
        fun alwaysEssential(pkg: String): Boolean = pkg == "dev.abhranilpaul.intent" ||
            pkg == "com.nolean.no_lean" || pkg.startsWith("com.nolean.no_lean.") || pkg in setOf(
                "com.android.settings", "com.android.systemui", "com.android.phone",
                "com.android.emergency", "com.android.permissioncontroller",
                "com.google.android.permissioncontroller", "com.android.packageinstaller",
                "com.google.android.packageinstaller",
            )
    }
}
