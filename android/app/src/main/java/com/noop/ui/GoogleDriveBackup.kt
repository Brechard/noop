package com.noop.ui

import android.content.Context
import android.net.Uri
import androidx.core.content.FileProvider
import com.google.android.gms.auth.api.identity.AuthorizationRequest
import com.google.android.gms.auth.api.identity.ClearTokenRequest
import com.google.android.gms.auth.api.identity.Identity
import com.google.android.gms.common.api.Scope
import com.noop.BuildConfig
import com.noop.data.DataBackup
import java.io.File
import java.io.IOException
import java.time.Instant
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.tasks.await
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.MultipartBody
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.asRequestBody
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONObject

/**
 * Direct Google Drive backup using Drive's hidden per-app `appDataFolder`.
 *
 * OAuth access tokens are short-lived and are never persisted by NOOP. Google Play services keeps
 * the user's grant and returns a fresh token after [AuthorizationClient.authorize] is called again.
 * The Android OAuth client is selected by package name + signing-certificate SHA-1 in Google Cloud;
 * there is deliberately no client secret in this repository or APK.
 */
object GoogleDriveBackup {
    const val SCOPE = "https://www.googleapis.com/auth/drive.appdata"

    private const val API = "https://www.googleapis.com/drive/v3"
    private const val UPLOAD_API = "https://www.googleapis.com/upload/drive/v3"
    private val JSON = "application/json; charset=utf-8".toMediaType()
    private val BACKUP = BackupSync.MIME.toMediaType()
    private val client = OkHttpClient()

    data class DriveFile(
        val id: String,
        val name: String,
        val modifiedMs: Long,
        val size: Long,
    )

    enum class BackupOutcome { SUCCESS, NEEDS_AUTHORIZATION, FAILED }

    class AuthorizationExpiredException(message: String) : IOException(message)

    fun authorizationRequest(): AuthorizationRequest =
        AuthorizationRequest.builder()
            .setRequestedScopes(listOf(Scope(SCOPE)))
            .build()

    /**
     * Obtain a token without showing UI. This succeeds after the user has connected once; if Google
     * requires consent/account selection again, callers receive null and leave that interaction for
     * the foreground screen.
     */
    suspend fun silentAccessToken(context: Context): String? {
        if (!BuildConfig.ENABLE_GOOGLE_DRIVE) return null
        return runCatching {
            val result = Identity.getAuthorizationClient(context)
                .authorize(authorizationRequest())
                .await()
            if (result.hasResolution()) null else result.accessToken
        }.getOrNull()
    }

    suspend fun backupNow(context: Context): BackupOutcome {
        val token = silentAccessToken(context) ?: return BackupOutcome.NEEDS_AUTHORIZATION
        return try {
            uploadSnapshot(context, token)
            BackupSyncPrefs.setDriveConnected(context, true)
            BackupSyncPrefs.setDriveLastBackupMs(context, System.currentTimeMillis())
            BackupOutcome.SUCCESS
        } catch (_: AuthorizationExpiredException) {
            clearAccessToken(context, token)
            BackupSyncPrefs.setDriveConnected(context, false)
            BackupOutcome.NEEDS_AUTHORIZATION
        } catch (_: Exception) {
            BackupOutcome.FAILED
        }
    }

    suspend fun clearAccessToken(context: Context, accessToken: String) {
        runCatching {
            Identity.getAuthorizationClient(context)
                .clearToken(
                    ClearTokenRequest.builder()
                        .setToken(accessToken)
                        .build(),
                )
                .await()
        }
    }

    suspend fun uploadSnapshot(
        context: Context,
        accessToken: String,
        nowMs: Long = System.currentTimeMillis(),
    ): DriveFile = withContext(Dispatchers.IO) {
        val dir = File(context.cacheDir, "backups").apply { mkdirs() }
        val staged = File(dir, BackupSync.snapshotName(nowMs))
        try {
            DataBackup.exportToFile(context, staged)
            val metadata = JSONObject()
                .put("name", staged.name)
                .put("parents", org.json.JSONArray().put("appDataFolder"))
                .toString()
                .toRequestBody(JSON)
            val multipart = MultipartBody.Builder()
                .setType("multipart/related".toMediaType())
                .addPart(metadata)
                .addPart(staged.asRequestBody(BACKUP))
                .build()
            val request = Request.Builder()
                .url("$UPLOAD_API/files?uploadType=multipart&fields=id,name,modifiedTime,size")
                .header("Authorization", "Bearer $accessToken")
                .post(multipart)
                .build()
            val created = client.newCall(request).execute().use { response ->
                if (!response.isSuccessful) throw driveError("upload", response.code, response.body?.string())
                parseFile(JSONObject(response.body?.string().orEmpty()))
            }
            // Retention is best-effort: a successful upload is still a valid backup even if a
            // transient list/delete request prevents pruning old snapshots this time.
            runCatching { prune(accessToken, BackupSyncPrefs.keepCount(context)) }
            created
        } finally {
            staged.delete()
        }
    }

    suspend fun listBackups(accessToken: String): List<DriveFile> = withContext(Dispatchers.IO) {
        val request = Request.Builder()
            .url(
                "$API/files?spaces=appDataFolder&q=trashed%3Dfalse" +
                    "&orderBy=modifiedTime%20desc&pageSize=1000" +
                    "&fields=files(id,name,modifiedTime,size)",
            )
            .header("Authorization", "Bearer $accessToken")
            .get()
            .build()
        client.newCall(request).execute().use { response ->
            if (!response.isSuccessful) throw driveError("list", response.code, response.body?.string())
            val files = JSONObject(response.body?.string().orEmpty()).optJSONArray("files")
                ?: return@use emptyList()
            buildList {
                for (i in 0 until files.length()) {
                    val parsed = parseFile(files.getJSONObject(i))
                    if (BackupSync.isBackupFile(parsed.name)) add(parsed)
                }
            }.sortedWith(
                compareByDescending<DriveFile> {
                    BackupSync.snapshotTimeMs(it.name) ?: it.modifiedMs
                }.thenBy { it.name },
            )
        }
    }

    suspend fun downloadForRestore(context: Context, accessToken: String, file: DriveFile): Uri =
        withContext(Dispatchers.IO) {
            val dir = File(context.cacheDir, "backups").apply { mkdirs() }
            val safeName = file.name.replace(Regex("[^A-Za-z0-9._-]"), "_")
            val dest = File(dir, "restore-$safeName")
            dest.delete()
            val request = Request.Builder()
                .url("$API/files/${file.id}?alt=media")
                .header("Authorization", "Bearer $accessToken")
                .get()
                .build()
            client.newCall(request).execute().use { response ->
                if (!response.isSuccessful) {
                    throw driveError("download", response.code, response.body?.string())
                }
                val body = response.body ?: throw IOException("Google Drive returned an empty backup.")
                dest.outputStream().use { body.byteStream().copyTo(it) }
            }
            FileProvider.getUriForFile(
                context,
                "${context.packageName}.fileprovider",
                dest,
            )
        }

    fun clearRestoreCache(context: Context) {
        File(context.cacheDir, "backups").listFiles()
            ?.filter { it.name.startsWith("restore-") }
            ?.forEach { it.delete() }
    }

    private suspend fun prune(accessToken: String, keep: Int) {
        val files = listBackups(accessToken)
        val canonical = files.filter { BackupSync.isSnapshot(it.name) }
            .sortedByDescending { BackupSync.snapshotTimeMs(it.name)!! }
        for (file in canonical.drop(keep)) {
            val request = Request.Builder()
                .url("$API/files/${file.id}")
                .header("Authorization", "Bearer $accessToken")
                .delete()
                .build()
            client.newCall(request).execute().use { response ->
                if (!response.isSuccessful && response.code != 404) {
                    throw driveError("prune", response.code, response.body?.string())
                }
            }
        }
    }

    private fun parseFile(json: JSONObject): DriveFile {
        val modified = json.optString("modifiedTime").takeIf { it.isNotBlank() }
            ?.let { runCatching { Instant.parse(it).toEpochMilli() }.getOrNull() }
            ?: 0L
        return DriveFile(
            id = json.getString("id"),
            name = json.optString("name", "NOOP backup"),
            modifiedMs = modified,
            size = json.optString("size").toLongOrNull() ?: 0L,
        )
    }

    private fun driveError(action: String, code: Int, body: String?): IOException {
        val googleMessage = runCatching {
            JSONObject(body.orEmpty()).optJSONObject("error")?.optString("message")
        }.getOrNull().orEmpty()
        val message =
            "Google Drive $action failed ($code)" +
                if (googleMessage.isBlank()) "." else ": $googleMessage"
        return if (code == 401) AuthorizationExpiredException(message) else IOException(message)
    }
}
