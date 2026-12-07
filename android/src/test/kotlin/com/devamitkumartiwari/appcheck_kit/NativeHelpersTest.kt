package com.devamitkumartiwari.appcheck_kit

import android.content.pm.ApplicationInfo
import com.devamitkumartiwari.appcheck_kit.generated.FlutterError
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertSame
import kotlin.test.assertTrue

class NativeHelpersTest {
    @Test
    fun `system flag detection`() {
        assertFalse(DeviceAppsReader.isSystem(null))
        assertFalse(DeviceAppsReader.isSystem(ApplicationInfo().apply { flags = 0 }))
        assertTrue(DeviceAppsReader.isSystem(ApplicationInfo().apply { flags = ApplicationInfo.FLAG_SYSTEM }))
        assertTrue(DeviceAppsReader.isSystem(ApplicationInfo().apply { flags = ApplicationInfo.FLAG_UPDATED_SYSTEM_APP }))
    }

    @Test
    fun `native errors carry the shared code`() {
        val e = NativeErrors.error(NativeErrors.NOT_FROM_STORE, "msg", 7)
        assertEquals("NOT_FROM_STORE", e.code)
        assertEquals("msg", e.message)
        assertEquals(7, e.details)
    }

    @Test
    fun `non-Play exceptions pass through unchanged`() {
        val original = IllegalStateException("boom")
        assertSame(original, GooglePlayUpdates.mapException(original))
        val flutter: Throwable = FlutterError("X", "y", null)
        assertSame(flutter, GooglePlayUpdates.mapException(flutter))
    }
}
