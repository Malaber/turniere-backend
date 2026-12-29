package re.turnie

import android.content.Context

object AppServices {
    // Debug retains the player workflow and permits fixture tests of viewer-only mode.
    var playerFeatures = true
    fun storage(key: String) = if (testApi != null) "demo-$key" else key
    var locale: java.util.Locale? = null
    fun localized(base: Context): Context {
        val language = locale ?: return base
        val config = android.content.res.Configuration(base.resources.configuration)
        config.setLocale(language)
        return base.createConfigurationContext(config)
    }
    // Instrumentation injects an in-memory server before launching the activity.
    var testApi: Api? = null
    fun create(context: Context, server: Server): Api = testApi ?: RailsApi(server, DeviceVault(context, server))
}
