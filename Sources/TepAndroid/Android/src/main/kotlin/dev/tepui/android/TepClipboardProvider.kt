package dev.tepui.android

import android.content.ClipData
import android.content.ClipDescription
import android.content.ContentResolver
import android.content.Context
import android.content.Intent
import android.util.Log
import androidx.core.content.FileProvider
import java.io.File
import java.util.UUID

/**
 * Lets another app read an image that this app copied, or a file that it shares. Android gives it the right to, for
 * that file only; `tepui_clipboard_paths.xml` names the folders there are to read from.
 */
class TepClipboardProvider : FileProvider() {
    /** Runs before any activity, on the only thread of the app that does something yet. */
    override fun onCreate(): Boolean {
        context?.let(TepJniBridge::configureEnvironment)
        return super.onCreate()
    }

    companion object {
        private fun authority(context: Context) = "${context.packageName}.tepui.clipboard"

        /** Null if the app took the provider out of its manifest. */
        internal fun clip(context: Context, path: String, text: String): ClipData? = runCatching {
            val uri = getUriForFile(context, authority(context), File(path))
            val type = context.contentResolver.getType(uri) ?: "image/*"
            if (text.isEmpty()) {
                ClipData(ClipDescription(null, arrayOf(type)), ClipData.Item(uri))
            } else {
                ClipData(ClipDescription(null, arrayOf(type, ClipDescription.MIMETYPE_TEXT_PLAIN)), ClipData.Item(text, null, uri))
            }
        }.onFailure { Log.w("TepUI", "The image can't be copied", it) }.getOrNull()

        /** What sends [files] to the app that the person chooses. Null as with [clip], or if a file isn't there. */
        internal fun sending(context: Context, files: List<String>): Intent? = runCatching {
            val uris = files.map { getUriForFile(context, authority(context), shareable(context, File(it))) }
            val types = uris.map { context.contentResolver.getType(it) ?: "application/octet-stream" }.distinct()
            val kinds = types.map { it.substringBefore('/') }.distinct()
            val type = types.singleOrNull() ?: kinds.singleOrNull()?.let { "$it/*" } ?: "*/*"
            val intent = if (uris.size == 1) {
                Intent(Intent.ACTION_SEND).putExtra(Intent.EXTRA_STREAM, uris[0])
            } else {
                Intent(Intent.ACTION_SEND_MULTIPLE).putParcelableArrayListExtra(Intent.EXTRA_STREAM, ArrayList(uris))
            }
            // The right to read goes with the clip, also to the preview in the list of apps.
            intent.clipData = ClipData(ClipDescription(null, types.toTypedArray()), ClipData.Item(uris[0])).apply {
                uris.drop(1).forEach { addItem(ClipData.Item(it)) }
            }
            intent.setType(type).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }.onFailure { Log.w("TepUI", "The file can't be shared", it) }.getOrNull()

        /** A file of the app's own folders is shared as a copy. TepCore deletes what is old in this folder. */
        private fun shareable(context: Context, file: File): File {
            val folder = File(context.cacheDir, "tmp/tepui-share")
            if (file.canonicalFile.startsWith(folder.canonicalFile)) return file
            return file.copyTo(File(folder, "${UUID.randomUUID()}/${file.name}"))
        }

        /** The path of a copy of the first image in [clip]. */
        internal fun copyOfImage(context: Context, clip: ClipData): String? {
            val uri = (0 until clip.itemCount).firstNotNullOfOrNull { clip.getItemAt(it).uri } ?: return null
            // Another app must not get this one to read its own private files.
            if (uri.scheme != ContentResolver.SCHEME_CONTENT) return null
            val owner = uri.authority?.let { context.packageManager.resolveContentProvider(it, 0) }?.packageName
            if (owner == context.packageName && uri.authority != authority(context)) return null
            return runCatching {
                val file = File(filesFolder(context), UUID.randomUUID().toString())
                context.contentResolver.openInputStream(uri)!!.use { from -> file.outputStream().use { from.copyTo(it) } }
                file.absolutePath
            }.onFailure { Log.w("TepUI", "The copied image can't be read", it) }.getOrNull()
        }
    }
}
