package com.iamapo.babytagebuch.core.data

import app.cash.sqldelight.db.SqlDriver
import app.cash.sqldelight.driver.native.NativeSqliteDriver
import com.iamapo.babytagebuch.core.data.db.DiaryDatabase

fun createDatabaseDriver(name: String = "diary.db"): SqlDriver =
    NativeSqliteDriver(DiaryDatabase.Schema, name)
