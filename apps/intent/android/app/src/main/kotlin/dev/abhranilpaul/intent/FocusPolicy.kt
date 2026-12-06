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
    val schedules: List<SchedulePolicy> = emptyList(),
) {
    fun active(now: Long, boot: String): Boolean =
        enabled && bootId == boot && now >= 0 && now < deadline && packages.isNotEmpty()

    fun blocks(pkg: String, now: Long, boot: String, essential: Set<String>): Boolean =
        active(now, boot) && pkg in packages && pkg !in essential &&
            !alwaysEssential(pkg) && now >= (grants[pkg] ?: 0L)

    fun armed(now: Long, boot: String): Boolean = active(now, boot) || schedules.any { it.enabled && it.packages.isNotEmpty() }
    fun owners(pkg: String, now: Long, boot: String, essential: Set<String>, local: LocalMoment): List<String> {
        if (pkg in essential || alwaysEssential(pkg)) return emptyList()
        val result = mutableListOf<Pair<String, String>>()
        if (blocks(pkg, now, boot, essential)) result.add("session:$sessionId" to title)
        for (rule in schedules) if (pkg in rule.packages && rule.occurrence(local) != null) result.add("schedule:${rule.id}" to rule.name)
        return result.sortedBy { it.first }.map { it.second }
    }
    fun anyActive(now: Long, boot: String, local: LocalMoment): Boolean = active(now, boot) || schedules.any { it.packages.isNotEmpty() && it.occurrence(local) != null }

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
