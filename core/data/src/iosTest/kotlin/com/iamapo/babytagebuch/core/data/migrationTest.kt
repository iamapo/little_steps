package com.iamapo.babytagebuch.core.data

import app.cash.sqldelight.driver.native.inMemoryDriver
import com.iamapo.babytagebuch.core.data.db.DiaryDatabase
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class MigrationTest {
    @Test
    fun v1ChildKeepsBirthDateAndGetsNoDueDate() {
        val driver = inMemoryDriver(DiaryDatabase.Schema)
        // Recreate the v1 table and run the 1 -> 2 migration on it.
        driver.execute(null, "DROP TABLE ChildEntity", 0)
        driver.execute(
            null,
            "CREATE TABLE ChildEntity (id TEXT NOT NULL PRIMARY KEY, name TEXT NOT NULL, birthDateEpochDay INTEGER NOT NULL, " +
                "updatedAt INTEGER NOT NULL, deletedAt INTEGER, isDirty INTEGER NOT NULL DEFAULT 1)",
            0,
        )
        driver.execute(null, "INSERT INTO ChildEntity VALUES ('c', 'Mia', 100, 5, NULL, 0)", 0)
        DiaryDatabase.Schema.migrate(driver, 1, 2)

        val child = DiaryDatabase(driver).childEntityQueries.selectById("c").executeAsOne()
        assertEquals(100L, child.birthDateEpochDay)
        assertEquals(0L, child.isDirty)
        assertNull(child.dueDateEpochDay)
    }

    @Test
    fun v2PhotoKeepsDataAndGetsNoLocation() {
        val driver = inMemoryDriver(DiaryDatabase.Schema)
        // Recreate the v2 table and run the 2 -> 3 migration on it.
        driver.execute(null, "DROP TABLE PhotoEntity", 0)
        driver.execute(
            null,
            "CREATE TABLE PhotoEntity (id TEXT NOT NULL PRIMARY KEY, childId TEXT NOT NULL, ownerId TEXT NOT NULL, " +
                "fileName TEXT NOT NULL, sortIndex INTEGER NOT NULL, updatedAt INTEGER NOT NULL, deletedAt INTEGER, " +
                "isDirty INTEGER NOT NULL DEFAULT 1)",
            0,
        )
        driver.execute(null, "INSERT INTO PhotoEntity VALUES ('p', 'c', 'e', 'a.heic', 0, 5, NULL, 0)", 0)
        DiaryDatabase.Schema.migrate(driver, 2, 3)

        val photo = DiaryDatabase(driver).photoEntityQueries.selectById("p").executeAsOne()
        assertEquals("a.heic", photo.fileName)
        assertNull(photo.latitude)
        assertNull(photo.longitude)
    }
}
