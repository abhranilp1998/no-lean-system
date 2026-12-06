package dev.abhranilpaul.intent

import org.junit.Assert.*
import org.junit.Test

class FocusPolicyTest {
    private val policy = FocusPolicy(3, true, "session", "Study", "boot", 500000,
        setOf("example.app.one", "example.app.two"), mapOf("example.app.one" to 100000))

    @Test fun breakOnlyAllowsOneApp() {
        assertFalse(policy.blocks("example.app.one", 99999, "boot", emptySet()))
        assertTrue(policy.blocks("example.app.two", 99999, "boot", emptySet()))
        assertTrue(policy.blocks("example.app.one", 100000, "boot", emptySet()))
    }
    @Test fun endBoundaryAndOtherAppsRemainFree() {
        assertTrue(policy.blocks("example.app.two", 499999, "boot", emptySet()))
        assertFalse(policy.blocks("example.app.two", 500000, "boot", emptySet()))
        assertFalse(policy.blocks("example.app.other", 1000, "boot", emptySet()))
    }
    @Test fun noRestrictionAcrossBootsOrWhenPaused() {
        assertFalse(policy.blocks("example.app.two", 1000, "new-boot", emptySet()))
        assertFalse(policy.copy(enabled = false).blocks("example.app.two", 1000, "boot", emptySet()))
    }
    @Test fun essentialAppsCannotBeBlockedEvenByBadConfig() {
        for (pkg in listOf("dev.abhranilpaul.intent", "com.nolean.no_lean", "com.nolean.no_lean.preview", "com.android.settings", "com.android.phone")) {
            assertFalse(policy.copy(packages = setOf(pkg)).blocks(pkg, 1000, "boot", emptySet()))
        }
        assertFalse(policy.blocks("example.app.two", 1000, "boot", setOf("example.app.two")))
    }
}
